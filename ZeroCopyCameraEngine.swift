import Foundation
import AVFoundation
import CoreVideo
import CoreImage
import Metal
import QuartzCore
import Combine
import UIKit
import SwiftUI
import os

/// Swift 6 跨队列传递独立深拷贝 CVPixelBuffer 的轻量包装（1:1 对齐 ProCameraService）
struct SendablePixelBufferBox: @unchecked Sendable {
    let buffer: CVPixelBuffer
}

/// Phase 6 成熟商业框架 1:1 采集与全屏 EVM 预览引擎（严格对齐 ProCameraService + VitalsPipeline + PulseAmplifier）：
/// - 采集规格一字不改：.hd1280x720 · 30fps · 32BGRA · Torch 1.0 · 中心 35% ROI (160..240) 步长 4 提取 RGB 均值
/// - 底层全屏预览：原生 AVCaptureVideoPreviewLayer 零拷贝硬件渲染（贴肤前清晰取景对准前臂内侧）
/// - EVM 叠加层：每 6 帧抽帧一次（5fps）深拷贝 CVPixelBuffer -> .utility renderQueue 运行 1:1 PulseAmplifier -> processedFrameStream
final class ZeroCopyCameraEngine: NSObject, ObservableObject, @unchecked Sendable {
    @Published @MainActor private(set) var isTorchOn: Bool = false
    @Published @MainActor private(set) var permissionDenied: Bool = false
    @Published @MainActor private(set) var previewSession: AVCaptureSession? = nil
    @Published @MainActor private(set) var activeTargetFPS: Int = 30

    let clockSync = DiagnosticClockSynchronizer()
    let diagnosticsRecorder = CameraDiagnosticsRecorder()

    let processedFrameStream = PassthroughSubject<UIImage, Never>()

    private weak var ppgProcessor: RealtimePPGProcessor?

    private let sessionQueue = DispatchQueue(label: "com.bpapppro.camera.hardware", qos: .userInitiated)
    private let captureQueue = DispatchQueue(label: "com.bpapppro.camera.capture", qos: .userInteractive)
    private let renderQueue = DispatchQueue(label: "com.vitals.pipeline.render", qos: .utility)

    private let amplifier = PulseAmplifier()

    private var captureSession: AVCaptureSession?
    private var videoDevice: AVCaptureDevice?
    private var desiredTorchEnabled: Bool = true
    private var activeTorchLevel: Float = 1.0
    private var isHardwareLockedForScan: Bool = false
    private var consecutiveRedSaturationFrames: Int = 0
    private var lastTorchAdjustTimestamp: TimeInterval = 0

    // 1:1 对齐 ProCameraCaptureProxy & VitalsPipeline 的抽帧与节流参数
    private var previewFrameCounter = 0
    private var previewFrameInterval = 6
    private let previewEmitInterval: TimeInterval = 1.0 / 12.0
    private var lastPreviewEmitTimestamp: TimeInterval = 0

    // Phase 7A: 60fps -> 30Hz 抗混叠隔离桥（保护旧 30Hz 算法不被 60fps 污染）
    private var configuredTargetFPS: Int = 30
    private var lastLegacyEmitPTSSec: Double?
    private var aaPrevR: Double = 0
    private var aaPrevG: Double = 0
    private var aaPrevB: Double = 0
    private var hasAAPrev: Bool = false

    init(device: MTLDevice? = nil) {
        super.init()
    }

    @MainActor
    func bind(to processor: RealtimePPGProcessor) {
        self.ppgProcessor = processor
        processor.onRequestHardwareLock = { [weak self] in
            self?.lockHardwareForPPG()
        }
        processor.onRequestHardwareUnlock = { [weak self] in
            self?.unlockHardwareForPPG()
        }
    }

    func start(torchEnabled: Bool = true, targetFPS: Int? = nil) {
        #if targetEnvironment(simulator)
        return
        #else
        let requestedFPS = targetFPS ?? configuredTargetFPS
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart(torchEnabled: torchEnabled, targetFPS: requestedFPS)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }
                if granted {
                    self.configureAndStart(torchEnabled: torchEnabled, targetFPS: requestedFPS)
                } else {
                    Task { @MainActor in self.permissionDenied = true }
                }
            }
        default:
            Task { @MainActor in self.permissionDenied = true }
        }
        #endif
    }

    /// Phase 7A Debug 专用：动态切换 30fps / 60fps 采集格式（保持 Phase 6.2 视觉与 30Hz 实时处理不受污染）
    func setTargetFPS(_ newFPS: Int) {
        let clamped = (newFPS >= 60) ? 60 : 30
        sessionQueue.async { [weak self] in
            guard let self, self.configuredTargetFPS != clamped else { return }
            self.configuredTargetFPS = clamped
            self.previewFrameInterval = (clamped == 60) ? 12 : 6
            self.lastLegacyEmitPTSSec = nil
            self.hasAAPrev = false
            if let device = self.videoDevice, let session = self.captureSession {
                let wasRunning = session.isRunning
                if wasRunning { session.stopRunning() }
                self.applyFrameRateFormatLocked(device: device, targetFPS: clamped)
                if wasRunning {
                    session.startRunning()
                    if self.desiredTorchEnabled {
                        usleep(120_000)
                        self.setTorchLocked(enabled: true)
                    }
                }
            }
            Task { @MainActor in self.activeTargetFPS = clamped }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.desiredTorchEnabled = false
            self.unlockHardwareLocked()
            self.setTorchLocked(enabled: false)
            if let session = self.captureSession, session.isRunning {
                session.stopRunning()
            }
        }
    }

    func setTorch(enabled: Bool) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.desiredTorchEnabled = enabled
            self.setTorchLocked(enabled: enabled)
        }
    }

    /// AVCaptureVideoPreviewLayer 挂载到运行中的 session 后，AVFoundation 会自动重置 torchMode 为 .off，此处延迟补开
    func reapplyTorchAfterPreviewAttach() {
        sessionQueue.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self,
                  self.desiredTorchEnabled,
                  let session = self.captureSession, session.isRunning,
                  let device = self.videoDevice,
                  !device.isTorchActive else { return }
            self.setTorchLocked(enabled: true)
        }
    }

    func lockHardwareForPPG() {
        lockHardwareForPPG(attempt: 0)
    }

    private func lockHardwareForPPG(attempt: Int) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            // Wait briefly if AE/AWB is mid-ramp so we never freeze exposure mid-transition
            if attempt < 3 && (device.isAdjustingExposure || device.isAdjustingWhiteBalance) {
                self.sessionQueue.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    self?.lockHardwareForPPG(attempt: attempt + 1)
                }
                return
            }
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                if device.isExposureModeSupported(.locked) {
                    device.exposureMode = .locked
                }
                if device.isWhiteBalanceModeSupported(.locked) {
                    device.whiteBalanceMode = .locked
                }
                if device.isFocusModeSupported(.locked) {
                    device.focusMode = .locked
                    device.setFocusModeLocked(lensPosition: 0.0)
                }
                if self.desiredTorchEnabled,
                   device.hasTorch, device.isTorchAvailable, device.isTorchModeSupported(.on),
                   !device.isTorchActive {
                    let level = max(0.35, min(1.0, self.activeTorchLevel))
                    do {
                        try device.setTorchModeOn(level: level)
                    } catch {
                        try? device.setTorchModeOn(level: 0.6)
                    }
                }
                self.isHardwareLockedForScan = true
            } catch {}
        }
    }

    func unlockHardwareForPPG() {
        sessionQueue.async { [weak self] in
            self?.unlockHardwareLocked()
        }
    }

    private func unlockHardwareLocked() {
        isHardwareLockedForScan = false
        consecutiveRedSaturationFrames = 0
        if activeTorchLevel < 0.99 {
            activeTorchLevel = 1.0
            if desiredTorchEnabled, let dev = videoDevice, dev.isTorchActive {
                try? dev.lockForConfiguration()
                try? dev.setTorchModeOn(level: 1.0)
                dev.unlockForConfiguration()
            }
        }
        guard let device = videoDevice else { return }
        let needsExp = device.exposureMode != .continuousAutoExposure
        let needsWB = device.whiteBalanceMode != .continuousAutoWhiteBalance
        let needsFocus = device.focusMode != .continuousAutoFocus
        guard needsExp || needsWB || needsFocus else { return }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if needsExp, device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            if needsWB, device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            if needsFocus, device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
        } catch {}
    }

    private func configureAndStart(torchEnabled: Bool, targetFPS: Int = 30) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.desiredTorchEnabled = torchEnabled
            let clampedFPS = (targetFPS >= 60) ? 60 : 30
            self.configuredTargetFPS = clampedFPS
            self.previewFrameInterval = (clampedFPS == 60) ? 12 : 6
            self.lastLegacyEmitPTSSec = nil
            self.hasAAPrev = false
            Task { @MainActor in self.activeTargetFPS = clampedFPS }
            if let existing = self.captureSession {
                if let dev = self.videoDevice {
                    self.applyFrameRateFormatLocked(device: dev, targetFPS: clampedFPS)
                }
                if !existing.isRunning { existing.startRunning() }
                Task { @MainActor in
                    if self.previewSession !== existing {
                        self.previewSession = existing
                    }
                }
                self.unlockHardwareLocked()
                usleep(120_000)
                self.setTorchLocked(enabled: self.desiredTorchEnabled)
                return
            }

            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                return
            }

            let session = AVCaptureSession()
            session.sessionPreset = session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high

            guard let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                return
            }

            session.beginConfiguration()
            session.addInput(input)

            let output = AVCaptureVideoDataOutput()
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: self.captureQueue)

            guard session.canAddOutput(output) else {
                session.commitConfiguration()
                return
            }
            session.addOutput(output)

            if let conn = output.connection(with: .video) {
                if #available(iOS 17.0, *) {
                    if conn.isVideoRotationAngleSupported(90) {
                        conn.videoRotationAngle = 90
                    }
                } else if conn.isVideoOrientationSupported {
                    conn.videoOrientation = .portrait
                }
            }
            session.commitConfiguration()

            do {
                try device.lockForConfiguration()
                self.applyFrameRateFormatLocked(device: device, targetFPS: clampedFPS, alreadyLocked: true)
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                    device.whiteBalanceMode = .continuousAutoWhiteBalance
                }
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.hasTorch {
                    device.torchMode = .off
                }
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {}

            self.videoDevice = device
            self.captureSession = session
            session.startRunning()

            Task { @MainActor in
                self.previewSession = session
            }

            if self.desiredTorchEnabled {
                usleep(120_000)
                self.setTorchLocked(enabled: true)
            }
        }
    }

    private func applyFrameRateFormatLocked(device: AVCaptureDevice, targetFPS: Int, alreadyLocked: Bool = false) {
        let desired = Double(targetFPS)
        do {
            if !alreadyLocked { try device.lockForConfiguration() }
            defer { if !alreadyLocked { device.unlockForConfiguration() } }

            if targetFPS >= 60 {
                // 优先选择支持 60fps 的 1280x720 格式，安全回退 30fps
                let candidate = device.formats.first { fmt in
                    let dims = CMVideoFormatDescriptionGetDimensions(fmt.formatDescription)
                    guard dims.width == 1280 && dims.height == 720 else { return false }
                    return fmt.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60.0 }
                } ?? device.formats.first { fmt in
                    fmt.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60.0 }
                }
                if let best = candidate {
                    device.activeFormat = best
                    let dur = CMTime(value: 1, timescale: 60)
                    device.activeVideoMinFrameDuration = dur
                    device.activeVideoMaxFrameDuration = dur
                    return
                }
            }
            let fps30 = CMTime(value: 1, timescale: 30)
            if let range = device.activeFormat.videoSupportedFrameRateRanges.first,
               range.minFrameRate <= min(desired, 30.0), range.maxFrameRate >= 30.0 {
                device.activeVideoMinFrameDuration = fps30
                device.activeVideoMaxFrameDuration = fps30
            }
        } catch {}
    }

    private func setTorchLocked(enabled: Bool) {
        guard let device = videoDevice, device.hasTorch, device.isTorchAvailable, device.isTorchModeSupported(.on) else {
            #if DEBUG
            print("[Camera] Torch unavailable. hasTorch=\(videoDevice?.hasTorch ?? false), available=\(videoDevice?.isTorchAvailable ?? false)")
            #endif
            Task { @MainActor in self.isTorchOn = false }
            return
        }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if enabled {
                do {
                    // 严格优先保持原始 ProCameraHardwareController 的 Torch 1.0 规格
                    try device.setTorchModeOn(level: 1.0)
                } catch {
                    // 机身偏热或硬件瞬态限流时自动回退至 0.6，防止静默熄灯
                    try device.setTorchModeOn(level: 0.6)
                }
            } else {
                device.torchMode = .off
            }
        } catch {
            #if DEBUG
            print("[Camera] setTorchLocked failed: \(error.localizedDescription)")
            #endif
            Task { @MainActor in self.isTorchOn = false }
            return
        }

        if enabled {
            let deadline = CACurrentMediaTime() + 0.25
            while !device.isTorchActive && CACurrentMediaTime() < deadline {
                usleep(10_000)
            }
        }
        let active = enabled && device.isTorchActive
        Task { @MainActor in self.isTorchOn = active }
    }
}

// MARK: - Capture Delegate（1:1 ProCameraCaptureProxy 逻辑 + 5fps PulseAmplifier）

extension ZeroCopyCameraEngine: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = CACurrentMediaTime()
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let relTime = clockSync.mapCameraPTS(pts)
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        // 1. 中心 35% ROI（160..240，步长 4）提取 RGB 均值（1:1 原版 computeRGBStats）
        guard let stats = extractRGBStats(pixelBuffer: pixelBuffer) else { return }

        // Phase 7A: 全量逐帧记录真实 CMTime PTS + RGB + 曝光/ISO/WB/Torch 状态（不受 30Hz 降采样影响）
        diagnosticsRecorder.recordFrame(
            pts: pts,
            relativeTimeSec: relTime,
            r: stats.r,
            g: stats.g,
            b: stats.b,
            device: videoDevice
        )

        // Anti-saturation torch regulation BEFORE AE lock: if Red clips flat (>=246) while Green is dim (<14),
        // gently lower torch level (1.0 -> 0.72 -> 0.50) so the optical pulse stays unsaturated with crisp systolic peaks.
        if !isHardwareLockedForScan && desiredTorchEnabled && stats.confidence > 0.55 {
            if stats.r >= 246.0 && stats.g < 14.0 {
                consecutiveRedSaturationFrames += 1
                if consecutiveRedSaturationFrames >= 8 && (now - lastTorchAdjustTimestamp) >= 0.45 && activeTorchLevel > 0.52 {
                    consecutiveRedSaturationFrames = 0
                    lastTorchAdjustTimestamp = now
                    let nextLevel: Float = activeTorchLevel > 0.80 ? 0.72 : 0.50
                    sessionQueue.async { [weak self] in
                        guard let self, !self.isHardwareLockedForScan, self.desiredTorchEnabled,
                              let dev = self.videoDevice, dev.hasTorch, dev.isTorchAvailable else { return }
                        do {
                            try dev.lockForConfiguration()
                            try dev.setTorchModeOn(level: nextLevel)
                            dev.unlockForConfiguration()
                            self.activeTorchLevel = nextLevel
                        } catch {}
                    }
                }
            } else {
                consecutiveRedSaturationFrames = 0
            }
        }

        // 1:1 对齐 VitalsPipeline 的 EVM 放大强度计算
        let currentAC = max(stats.r, stats.g, stats.b) - min(stats.r, stats.g, stats.b)
        let currentDC = (stats.r + stats.g + stats.b) / 3.0
        let amplifierIntensity = currentAC / max(currentDC, 1.0)

        // Use exact hardware exposure CMTime PTS (zero main-thread scheduling jitter!)
        let hardwareTimestamp = (pts.isValid && pts.seconds.isFinite && pts.seconds > 0) ? pts.seconds : now

        // Phase 7A 隔离策略：60fps 模式下对旧 30Hz 处理器做抗混叠 2-tap 低通降采样，绝不污染 30Hz 滤波与心率
        var shouldFeedLegacy = true
        var feedR = stats.r
        var feedG = stats.g
        var feedB = stats.b

        if configuredTargetFPS >= 60 {
            if let lastEmit = lastLegacyEmitPTSSec, (hardwareTimestamp - lastEmit) < (1.0 / 30.0 - 0.0025) {
                shouldFeedLegacy = false
                aaPrevR = stats.r
                aaPrevG = stats.g
                aaPrevB = stats.b
                hasAAPrev = true
            } else {
                lastLegacyEmitPTSSec = hardwareTimestamp
                if hasAAPrev {
                    feedR = 0.5 * (aaPrevR + stats.r)
                    feedG = 0.5 * (aaPrevG + stats.g)
                    feedB = 0.5 * (aaPrevB + stats.b)
                }
                aaPrevR = stats.r
                aaPrevG = stats.g
                aaPrevB = stats.b
                hasAAPrev = true
            }
        }

        if shouldFeedLegacy {
            DispatchQueue.main.async { [weak self] in
                self?.ppgProcessor?.ingestOpticalFrame(
                    timestamp: hardwareTimestamp,
                    rMean: feedR,
                    gMean: feedG,
                    bMean: feedB,
                    fingerConfidence: stats.confidence,
                    redGlow: stats.redGlow
                )
            }
        }

        // 2. 1:1 原版 6 帧抽帧（5fps）深拷贝 + PulseAmplifier EVM 放大
        previewFrameCounter += 1
        guard previewFrameCounter >= previewFrameInterval else { return }
        previewFrameCounter = 0

        guard now - lastPreviewEmitTimestamp >= previewEmitInterval else { return }
        lastPreviewEmitTimestamp = now

        guard let previewCopy = copyPixelBuffer(pixelBuffer) else { return }
        let boxed = SendablePixelBufferBox(buffer: previewCopy)
        let amplifierRef = self.amplifier
        let stream = self.processedFrameStream

        renderQueue.async {
            guard let image = amplifierRef.amplifyPulse(
                in: boxed.buffer,
                intensity: amplifierIntensity
            ) else { return }

            DispatchQueue.main.async {
                stream.send(image)
            }
        }
    }

    private struct OpticalStats {
        let r, g, b: Double
        let confidence: Float
        let redGlow: Float
    }

    private func extractRGBStats(pixelBuffer: CVPixelBuffer) -> OpticalStats? {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard width > 0, height > 0, bytesPerRow > 0,
              let base = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return nil
        }

        let ptr = base.assumingMemoryBound(to: UInt8.self)
        let roi = min(max(Int(Double(min(width, height)) * 0.35), 160), 240)
        let roiW = min(roi, width)
        let roiH = min(roi, height)
        let startX = (width - roiW) / 2
        let startY = (height - roiH) / 2

        var sumR = 0, sumG = 0, sumB = 0, count = 0
        for y in stride(from: startY, to: startY + roiH, by: 4) {
            let row = y * bytesPerRow
            for x in stride(from: startX, to: startX + roiW, by: 4) {
                let off = row + x * 4
                sumB += Int(ptr[off])
                sumG += Int(ptr[off + 1])
                sumR += Int(ptr[off + 2])
                count += 1
            }
        }
        guard count > 0 else { return nil }

        let r = Double(sumR) / Double(count)
        let g = Double(sumG) / Double(count)
        let b = Double(sumB) / Double(count)

        let bg = max(g + b, 1.0)
        let redRatio = r / bg
        let conf: Float = r > 50.0 ? Float(min(1.0, max(0.0, (redRatio - 1.2) / 1.3))) : 0.0
        let glow: Float = Float(min(1.0, max(0.18, r / 225.0)))
        return OpticalStats(r: r, g: g, b: b, confidence: conf, redGlow: glow)
    }

    /// 1:1 对齐 ProCameraCaptureProxy.copyPixelBuffer
    private func copyPixelBuffer(_ source: CVPixelBuffer) -> CVPixelBuffer? {
        let width = CVPixelBufferGetWidth(source)
        let height = CVPixelBufferGetHeight(source)
        let format = CVPixelBufferGetPixelFormatType(source)

        var destination: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width, height, format, nil,
            &destination
        )
        guard status == kCVReturnSuccess, let destination else { return nil }

        CVPixelBufferLockBaseAddress(source, .readOnly)
        CVPixelBufferLockBaseAddress(destination, [])
        defer {
            CVPixelBufferUnlockBaseAddress(source, .readOnly)
            CVPixelBufferUnlockBaseAddress(destination, [])
        }

        guard let sourceBase = CVPixelBufferGetBaseAddress(source),
              let destinationBase = CVPixelBufferGetBaseAddress(destination) else {
            return nil
        }

        let sourceBytesPerRow = CVPixelBufferGetBytesPerRow(source)
        let destinationBytesPerRow = CVPixelBufferGetBytesPerRow(destination)
        let copyLength = min(sourceBytesPerRow, destinationBytesPerRow)

        for row in 0..<height {
            memcpy(
                destinationBase.advanced(by: row * destinationBytesPerRow),
                sourceBase.advanced(by: row * sourceBytesPerRow),
                copyLength
            )
        }
        return destination
    }
}

// MARK: - Full-Screen Camera + PulseAmplifier EVM Preview View（1:1 对齐 ProCameraPreviewView）

struct FullScreenCameraEVMPreviewView: UIViewRepresentable {
    @ObservedObject var cameraEngine: ZeroCopyCameraEngine
    /// 贴肤前为 0.0（清晰实景对准手臂内侧）；贴肤后渐入至 0.85（温润红光 EVM 脉搏微搏动）
    let evmOverlayOpacity: Double

    func makeUIView(context: Context) -> PreviewContainer {
        let container = PreviewContainer()
        container.backgroundColor = UIColor(red: 0.03, green: 0.015, blue: 0.02, alpha: 1.0)
        container.clipsToBounds = true

        // L1 底层：原生硬件零拷贝全屏相机预览
        let previewLayer = AVCaptureVideoPreviewLayer()
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = container.bounds
        container.layer.insertSublayer(previewLayer, at: 0)
        context.coordinator.previewLayer = previewLayer

        // L2 叠加层：5fps PulseAmplifier EVM 色彩放大层（贴肤后自然淡入）
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.backgroundColor = .clear
        imageView.isUserInteractionEnabled = false
        imageView.alpha = CGFloat(evmOverlayOpacity)
        imageView.frame = container.bounds
        container.addSubview(imageView)
        context.coordinator.evmImageView = imageView

        context.coordinator.subscribe(to: cameraEngine.processedFrameStream)
        return container
    }

    func updateUIView(_ container: PreviewContainer, context: Context) {
        context.coordinator.layoutLayers(in: container.bounds)

        if let session = cameraEngine.previewSession,
           let previewLayer = context.coordinator.previewLayer,
           previewLayer.session !== session {
            previewLayer.session = session
            previewLayer.videoGravity = .resizeAspectFill
            if let conn = previewLayer.connection {
                if #available(iOS 17.0, *) {
                    if conn.isVideoRotationAngleSupported(90) {
                        conn.videoRotationAngle = 90
                    }
                } else if conn.isVideoOrientationSupported {
                    conn.videoOrientation = .portrait
                }
            }
            cameraEngine.reapplyTorchAfterPreviewAttach()
        }

        if let evmView = context.coordinator.evmImageView {
            let targetAlpha = CGFloat(evmOverlayOpacity)
            if abs(evmView.alpha - targetAlpha) > 0.01 {
                UIView.animate(withDuration: 0.35, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
                    evmView.alpha = targetAlpha
                }
            }
        }
    }

    static func dismantleUIView(_ container: PreviewContainer, coordinator: Coordinator) {
        coordinator.unsubscribe()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class PreviewContainer: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            if let previewLayer = layer.sublayers?
                .first(where: { $0 is AVCaptureVideoPreviewLayer })
                as? AVCaptureVideoPreviewLayer {
                previewLayer.frame = bounds
            }
            if let imageView = subviews.first as? UIImageView {
                imageView.frame = bounds
            }
        }
    }

    @MainActor
    final class Coordinator {
        var previewLayer: AVCaptureVideoPreviewLayer?
        var evmImageView: UIImageView?
        private var cancellable: AnyCancellable?

        func subscribe(to publisher: PassthroughSubject<UIImage, Never>) {
            cancellable?.cancel()
            cancellable = publisher
                .receive(on: DispatchQueue.main)
                .sink { [weak self] image in
                    self?.evmImageView?.image = image
                }
        }

        func unsubscribe() {
            cancellable?.cancel()
            cancellable = nil
        }

        func layoutLayers(in bounds: CGRect) {
            previewLayer?.frame = bounds
            evmImageView?.frame = bounds
        }
    }
}

// MARK: - PulseAmplifier（1:1 原始成熟商业实现，完整保留）

/// 基于 Eulerian Video Magnification (EVM) 的脉搏波信号放大器。
final class PulseAmplifier: @unchecked Sendable {

    private let context = CIContext(options: [.useSoftwareRenderer: false])

    init() {}

    /// 基于实时 PPG 信号强度对摄像头画面做动态色彩放大。
    func amplifyPulse(in pixelBuffer: CVPixelBuffer, intensity: Double) -> UIImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let imageExtent = ciImage.extent

        guard let filter = CIFilter(name: "CIColorMatrix") else {
            return fallbackImage(from: pixelBuffer)
        }

        let baseGain: Double = 35.0
        let rawFactor = intensity * baseGain
        let amplificationFactor = CGFloat(min(max(rawFactor, 0.0), 0.70))

        let redVector = CIVector(
            x: 1.15 + amplificationFactor,
            y: 0.0,
            z: 0.0,
            w: 0.0
        )
        let greenVector = CIVector(
            x: -amplificationFactor * 0.25,
            y: max(0.1, 1.0 - amplificationFactor),
            z: 0.0,
            w: 0.0
        )
        let blueVector = CIVector(
            x: -amplificationFactor * 0.25,
            y: 0.0,
            z: max(0.1, 1.0 - amplificationFactor),
            w: 0.0
        )

        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(redVector, forKey: "inputRVector")
        filter.setValue(greenVector, forKey: "inputGVector")
        filter.setValue(blueVector, forKey: "inputBVector")

        guard let outputImage = filter.outputImage,
              let cgImage = context.createCGImage(outputImage, from: imageExtent) else {
            return fallbackImage(from: pixelBuffer)
        }

        return UIImage(cgImage: cgImage)
    }

    private func fallbackImage(from pixelBuffer: CVPixelBuffer) -> UIImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
