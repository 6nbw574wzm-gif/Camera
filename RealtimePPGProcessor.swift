import Foundation
import Accelerate
import Combine
import UIKit

/// 底层传感器/算法子状态（供 ScanFlowCoordinator 编排四阶段流程）
enum PPGPipelinePhase: Equatable, Sendable {
    case idle           // 未放手指或暂停采集
    case warmup         // 接触预热（前 20 帧 ~0.65s）
    case acquiring      // 采集 105 帧并验证脉搏（与 03->02->01 倒计时并行）
    case lockedReady    // rPPG 已锁定且硬件已锁死，等待或正在录制
    case recording      // 正式倒计时录制中（15s / 20s / 30s）
    case weakSignal     // 录制期手指微动导致信号短暂偏弱
    case readingDone    // 当前轮次采集达标结束
}

/// Phase 4 实时 PPG + CoreML 处理器
/// 职责边界：
/// - 专职 30Hz 光学信号处理、双通道共识锁脉搏、单步因果波形驱动、CPU_ONLY CoreML 滚动收敛
/// - 流程节奏、倒计时、双轮衔接与触觉双锚点统一交由 ScanFlowCoordinator 编排
@MainActor
final class RealtimePPGProcessor: ObservableObject {

    // MARK: - Published Telemetry

    @Published private(set) var pipelinePhase: PPGPipelinePhase = .idle
    @Published private(set) var recordingProgress: Double = 0.0
    @Published private(set) var currentBPM: Double? = nil
    @Published private(set) var currentHRV: Double? = nil
    @Published private(set) var flowLabel: String = "--"
    @Published private(set) var signalLevel: Int = 1
    @Published private(set) var nsqi: Double = 0.0
    @Published private(set) var snr: Double = 0.0
    @Published private(set) var isHardwareLocked: Bool = false
    @Published private(set) var isFingerPresent: Bool = false

    // MARK: - CoreML Vascular Age Telemetry

    @Published var userChronologicalAge: Int = 65
    @Published private(set) var vascularAge: Double? = nil
    @Published private(set) var isVascularAgeConverged: Bool = false
    @Published private(set) var mlSampleCount: Int = 0
    @Published private(set) var mlRecentSpread: Double = 0.0
    @Published private(set) var activeVisualTier: VascularVisualTier = .balanced
    @Published private(set) var activeAgeGap: Double? = nil
    @Published private(set) var isCoreMLReady: Bool = false
    @Published private(set) var isFingerOverPressed: Bool = false
    @Published private(set) var morphologyQuality: Double = 0.0
    @Published private(set) var lastPeakIndex: Int = 0
    @Published private(set) var lastTop80Width: Int = 0

    // MARK: - Phase 7A Diagnostics Telemetry (仅记录，不改变任何既有算法)

    @Published private(set) var latestPhase7AArchiveURL: URL? = nil
    @Published private(set) var latestPhase7ASHA256: String? = nil
    @Published private(set) var latestPhase7BResult: Phase7BAnalysisResult? = nil
    @Published private(set) var latestRecordedCameraFrames: [CameraDiagnosticsRecorder.CameraFrameRecord] = []
    @Published private(set) var phase7ATrialIndex: Int = 0
    @Published private(set) var lastCompletedScanTimestamp: TimeInterval? = nil

    weak var cameraEngineForDiagnostics: ZeroCopyCameraEngine?
    private let motionRecorder = MotionDiagnosticsRecorder()
    private var preScanThermalState: String = "nominal"

    // MARK: - Coordinator Hooks

    let renderBridge: VascularRenderStateBridge
    var onRequestHardwareLock: (() -> Void)?
    var onRequestHardwareUnlock: (() -> Void)?
    var onFingerDetected: (() -> Void)?
    var onFingerRemoved: (() -> Void)?
    var onPPGLocked: (() -> Void)?
    var onReadingCompleted: ((VascularReadingSnapshot) -> Void)?
    /// Read-only fan-out for the auxiliary OmniCardio monitor; scan ownership stays with the Coordinator.
    var onCardioReadingArmed: (() -> Void)?
    var onCardioPPGSample: ((TimeInterval, Float, PPGPipelinePhase, Double, Bool) -> Void)?
    /// Raw locked-channel optical intensity + hardware PTS for zero-phase 125 Hz OmniCardio inference.
    var onCardioRawOpticalSample: ((TimeInterval, Double, PPGPipelinePhase, Double, Bool) -> Void)?

    // MARK: - Configuration (set per reading by Coordinator)

    private var activeReadingIndex: Int = 1
    private var targetRecordDuration: TimeInterval = 15.0
    private var isAcceptingFrames: Bool = true
    private var cachedPreviousMapping: VascularParameterMapper.VisualMapping? = nil
    private var cachedPreviousVascularAge: Double? = nil

    // MARK: - DSP & ML

    private let samplingRate = 30.0
    private let requiredWarmupFrames = 20
    private let minimumValidationFrames = 105
    private let stabilizationFrames = 20

    private let causalFilter = CausalPPGBiquadFilter(samplingRate: 30.0)
    private let dspAnalyzer = PPGWindowAnalyzer()
    private let vascularAgeEstimator = VascularAgeEstimator()
    let parameterMapper = VascularParameterMapper()

    private enum LiveOpticalChannel {
        case red
        case green
    }
    private var activeLiveChannel: LiveOpticalChannel = .red
    private var isLiveChannelLocked: Bool = false
    private var warmupGreenSum: Double = 0.0
    private var warmupRedSum: Double = 0.0
    private var channelDistressFrames: Int = 0

    private var greenValues: [Double] = []
    private var redValues: [Double] = []
    private var dcBuffer: [Double] = []
    private var perfusionIndex: Double = 0.0

    private var warmupCount: Int = 0
    private var lockedFrameCount: Int = 0
    private var consecutiveValidWindows: Int = 0
    private var consecutiveInvalidWindows: Int = 0
    private var recordingStartTimestamp: TimeInterval?
    private var previousValidatedBPM: Double?
    private var isAnalyzingWindow = false
    private var isRunningVascularML = false
    private var lastSelectedChannel: String = "green"
    private var lastMLUpdate: VascularAgeEstimator.EstimateUpdate? = nil
    private var lastFrameTimestamp: TimeInterval = 0
    private var overPressedSkippedCount: Int = 0
    private var beatCounter: UInt32 = 0
    private var lastHUDPublish: TimeInterval = 0
    private var smoothedPresence: Float = 0.0
    private var lostFramesCount = 0

    init(renderBridge: VascularRenderStateBridge) {
        self.renderBridge = renderBridge
        self.isCoreMLReady = vascularAgeEstimator.isModelLoaded
    }

    // MARK: - Coordinator Control API

    /// 为新一轮测量布防（双轮模式下注入 R1 缓存的视觉档位，保证跨轮连贯不跳变）
    func armForReading(
        readingIndex: Int,
        duration: TimeInterval,
        cachedMapping: VascularParameterMapper.VisualMapping?,
        cachedAge: Double?,
        unlockHardware: Bool
    ) {
        activeReadingIndex = readingIndex
        targetRecordDuration = duration
        cachedPreviousMapping = cachedMapping
        cachedPreviousVascularAge = cachedAge
        isAcceptingFrames = true
        onCardioReadingArmed?()

        if readingIndex <= 1 {
            latestPhase7BResult = nil
            latestRecordedCameraFrames.removeAll(keepingCapacity: false)
        }
        resetBuffersOnly()

        // 若有上一轮缓存的个体化结果，保持该视觉风格基准，避免 R2 突然退回中性态造成视觉割裂
        if let cached = cachedMapping {
            activeVisualTier = cached.tier
            activeAgeGap = cached.ageGap
            if let prevAge = cachedAge {
                vascularAge = prevAge
                isVascularAgeConverged = true
            }
            pushVisualMappingToBridge(cached)
        } else {
            activeVisualTier = .balanced
            activeAgeGap = nil
            vascularAge = nil
            isVascularAgeConverged = false
            pushVisualMappingToBridge(VascularParameterMapper.neutralBaseline)
        }

        if unlockHardware && isHardwareLocked {
            isHardwareLocked = false
            onRequestHardwareUnlock?()
        }

        // 若手指此刻已经贴在镜头上（例如双轮 R1->R2 无缝衔接），直接进入本轮预热采集
        if isFingerPresent {
            pipelinePhase = .warmup
            warmupCount = 0
            onFingerDetected?()
        } else {
            pipelinePhase = .idle
        }
    }

    /// Settling 倒计时（03->02->01）播完且底层 rPPG 已锁定时，由 Coordinator 正式启动录制计表
    func beginRecordingPhase() {
        guard pipelinePhase == .lockedReady || pipelinePhase == .acquiring else { return }
        pipelinePhase = .recording
        recordingStartTimestamp = nil
        recordingProgress = 0.0
        lockedFrameCount = 0

        // Phase 7A: 启动双时钟锚点、全量相机记录、CoreMotion 与系统遥测
        if let cam = cameraEngineForDiagnostics {
            preScanThermalState = SystemTelemetryMonitor.thermalStateString()
            cam.clockSync.resetForNewSession()
            cam.diagnosticsRecorder.startRecording(targetFPS: cam.activeTargetFPS)
            motionRecorder.start(clockSync: cam.clockSync, updateHz: 50.0)
            SystemTelemetryMonitor.shared.start(clockSync: cam.clockSync)
        }
    }

    /// 进入分析/中继/报告期时暂停采集计算，但保持柔和实时血流背景
    func pauseAcquisitionForTransition(keepVesselVisible: Bool) {
        isAcceptingFrames = false
        pipelinePhase = .readingDone
        if !keepVesselVisible {
            renderBridge.update {
                $0.targetEmergence = 0.0
                $0.useLivePPGDrive = false
            }
        }
    }

    /// 彻底重置会话（含清除跨轮缓存）
    func resetAllSessions(unlockHardware: Bool = true) {
        cachedPreviousMapping = nil
        cachedPreviousVascularAge = nil
        isAcceptingFrames = true
        isFingerPresent = false
        lostFramesCount = 0
        latestPhase7BResult = nil
        latestRecordedCameraFrames.removeAll(keepingCapacity: false)
        resetBuffersOnly()
        pipelinePhase = .idle

        activeVisualTier = .balanced
        activeAgeGap = nil
        vascularAge = nil
        isVascularAgeConverged = false
        pushVisualMappingToBridge(VascularParameterMapper.neutralBaseline)

        renderBridge.update {
            $0.fingerPresence = 0.0
            $0.targetEmergence = 0.0
            $0.useLivePPGDrive = false
        }

        if unlockHardware && isHardwareLocked {
            isHardwareLocked = false
            onRequestHardwareUnlock?()
        }
    }

    func updateUserAge(_ newAge: Int) {
        userChronologicalAge = min(100, max(18, newAge))
        if isVascularAgeConverged {
            applyCurrentMappingToBridge()
        }
    }

    // MARK: - 30Hz Optical Frame Ingest

    func ingestOpticalFrame(
        timestamp: TimeInterval,
        rMean: Double,
        gMean: Double,
        bMean: Double,
        fingerConfidence: Float,
        redGlow: Float
    ) {
        lastFrameTimestamp = timestamp
        let snap = renderBridge.read()
        if snap.useSimulatedFinger { return }

        smoothedPresence = smoothedPresence * 0.76 + fingerConfidence * 0.24
        let detectedNow = smoothedPresence > 0.52

        if detectedNow {
            lostFramesCount = 0
        } else {
            lostFramesCount += 1
        }

        // 手指离开防抖（0.4s 确认移开）
        if !detectedNow && lostFramesCount >= 12 {
            let wasPresent = isFingerPresent
            isFingerPresent = false
            if wasPresent && isAcceptingFrames {
                handlePhysicalFingerRemoved()
            }
            if isAcceptingFrames {
                renderBridge.update {
                    $0.fingerPresence = self.smoothedPresence
                    $0.targetEmergence = 0.0
                    $0.cameraRedGlow = redGlow
                    $0.useLivePPGDrive = false
                }
            }
            return
        }

        // 在中继/报告暂停期：仅更新手指存在状态与柔和背景脉搏，不推进状态机
        if !isAcceptingFrames {
            if detectedNow {
                isFingerPresent = true
                let dominant = sampleForLockedChannel(rMean: rMean, gMean: gMean)
                let stepOut = causalFilter.step(rawOpticalMean: dominant)
                if stepOut.isBeatPeak { beatCounter &+= 1 }
                renderBridge.appendWaveSample(stepOut.normalizedWave)
                renderBridge.update {
                    $0.fingerPresence = self.smoothedPresence
                    $0.cameraRedGlow = redGlow
                    $0.livePulseValue = stepOut.pulseEnvelope
                    $0.beatTriggerCounter = self.beatCounter
                    $0.useLivePPGDrive = true
                }
            }
            return
        }

        guard detectedNow || isFingerPresent else {
            renderBridge.update {
                $0.fingerPresence = self.smoothedPresence
                $0.targetEmergence = 0.0
                $0.cameraRedGlow = redGlow
                $0.useLivePPGDrive = false
            }
            return
        }

        // 首次检测到手指进入
        if !isFingerPresent {
            isFingerPresent = true
            warmupCount = 0
            warmupGreenSum = 0.0
            warmupRedSum = 0.0
            isLiveChannelLocked = false
            channelDistressFrames = 0
            pipelinePhase = .warmup
            onFingerDetected?()
        }

        // Stage 1: 接触预热（前 20 帧 ~0.65s）并在预热结束时一次性锁死最优光学通道（消除帧间 190 级跳变！）
        if pipelinePhase == .warmup {
            warmupCount += 1
            warmupGreenSum += gMean
            warmupRedSum += rMean
            renderBridge.update {
                $0.fingerPresence = self.smoothedPresence
                $0.targetEmergence = Float(self.warmupCount) / Float(self.requiredWarmupFrames) * 0.24
                $0.cameraRedGlow = redGlow
                $0.useLivePPGDrive = false
            }
            if warmupCount >= requiredWarmupFrames {
                let avgG = warmupGreenSum / Double(max(1, warmupCount))
                let avgR = warmupRedSum / Double(max(1, warmupCount))
                // Prefer Green when bright enough (>=16) OR when Red is hard-saturated (>=246); otherwise lock Red
                if avgG >= 16.0 || (avgR >= 246.0 && avgG >= 6.0) {
                    activeLiveChannel = .green
                } else {
                    activeLiveChannel = .red
                }
                isLiveChannelLocked = true
                lastSelectedChannel = (activeLiveChannel == .green) ? "green" : "red"
                causalFilter.reset()
                dcBuffer.removeAll(keepingCapacity: true)
                pipelinePhase = .acquiring
            }
            return
        }

        // Hysteresis distress guard: only switch locked channel if clipped (>=252) or dark (<4) for 15 straight frames
        let activeRaw = sampleForLockedChannel(rMean: rMean, gMean: gMean)
        let inDistress = (activeLiveChannel == .red && rMean >= 252.0 && gMean >= 8.0)
            || (activeLiveChannel == .green && gMean < 4.0 && rMean < 248.0)
        if inDistress {
            channelDistressFrames += 1
            if channelDistressFrames >= 15 {
                activeLiveChannel = (activeLiveChannel == .red) ? .green : .red
                lastSelectedChannel = (activeLiveChannel == .green) ? "green" : "red"
                channelDistressFrames = 0
                causalFilter.reset()
                dcBuffer.removeAll(keepingCapacity: true)
            }
        } else {
            channelDistressFrames = 0
        }

        let dominantSignal = sampleForLockedChannel(rMean: rMean, gMean: gMean)
        dcBuffer.append(dominantSignal)
        if dcBuffer.count > 45 { dcBuffer.removeFirst() }
        let dc = dcBuffer.reduce(0, +) / Double(max(dcBuffer.count, 1))
        let ac = abs(dominantSignal - dc)
        if dc > 0 { perfusionIndex = (ac / dc) * 100.0 }

        // 逐帧因果滤波 -> 零延迟驱动 Metal 血管搏动波 + 青蓝波形
        let stepOut = causalFilter.step(rawOpticalMean: dominantSignal)
        if stepOut.isBeatPeak {
            beatCounter &+= 1
        }
        renderBridge.appendWaveSample(stepOut.normalizedWave)
        onCardioPPGSample?(timestamp, stepOut.normalizedWave, pipelinePhase, nsqi, isFingerOverPressed)
        onCardioRawOpticalSample?(timestamp, dominantSignal, pipelinePhase, nsqi, isFingerOverPressed)

        greenValues.append(gMean)
        redValues.append(rMean)

        if pipelinePhase == .acquiring && greenValues.count > 210 {
            greenValues.removeFirst(greenValues.count - 210)
            redValues.removeFirst(redValues.count - 210)
        }

        // 血管生长进度
        let emergenceTarget: Float = {
            switch pipelinePhase {
            case .acquiring:
                let frac = Float(greenValues.count) / Float(minimumValidationFrames)
                return min(0.92, 0.26 + frac * 0.66)
            case .lockedReady, .recording, .weakSignal, .readingDone:
                return 1.0
            default:
                return 0.0
            }
        }()

        let sqiConf = Float(min(1.0, max(0.32, nsqi > 0 ? nsqi / 0.70 : 0.80)))
        renderBridge.update {
            $0.fingerPresence = self.smoothedPresence
            $0.targetEmergence = emergenceTarget
            $0.cameraRedGlow = redGlow
            $0.signalConfidence = (self.pipelinePhase == .weakSignal) ? 0.34 : sqiConf
            $0.livePulseValue = stepOut.pulseEnvelope
            $0.beatTriggerCounter = self.beatCounter
            $0.useLivePPGDrive = true
            if let bpm = self.currentBPM {
                $0.bpm = Float(bpm)
            }
        }

        switch pipelinePhase {
        case .acquiring:
            if greenValues.count >= minimumValidationFrames,
               (greenValues.count == minimumValidationFrames || greenValues.count % 10 == 0) {
                triggerWindowValidation(forLocking: true)
            }

        case .lockedReady:
            // 已锁死硬件但 Settling 03->02->01 倒计时仍在最后收尾，持续保活采样
            if greenValues.count % 20 == 0 {
                triggerWindowValidation(forLocking: false)
            }

        case .recording, .weakSignal:
            if recordingStartTimestamp == nil {
                recordingStartTimestamp = timestamp
            }
            lockedFrameCount += 1

            if let start = recordingStartTimestamp {
                let elapsed = max(0, timestamp - start)
                let prog = min(1.0, elapsed / targetRecordDuration)
                if timestamp - lastHUDPublish >= 0.1 || prog >= 1.0 {
                    lastHUDPublish = timestamp
                    recordingProgress = prog
                }
                if elapsed >= targetRecordDuration {
                    completeCurrentReading()
                    return
                }
            }

            if lockedFrameCount >= stabilizationFrames {
                if greenValues.count % 20 == 0 {
                    triggerWindowValidation(forLocking: false)
                }
                // 每秒跑 1 次 CPU_ONLY CoreML 血管年龄滚动推理
                if lockedFrameCount % 30 == 0 {
                    triggerRollingVascularAgeInference()
                }
            }

        default:
            break
        }
    }

    // MARK: - CoreML Rolling Inference

    private func triggerRollingVascularAgeInference() {
        guard !isRunningVascularML else { return }
        guard greenValues.count >= 150 else { return }
        isRunningVascularML = true

        let windowSize = min(180, greenValues.count)
        let useGreen = (activeLiveChannel == .green)
        let chosenChannel = useGreen ? "green" : "red"
        let rawSlice = Array((useGreen ? greenValues : redValues).suffix(windowSize))
        let refBPM = currentBPM
        let currentNSQI = nsqi
        let estimator = vascularAgeEstimator

        Task.detached(priority: .utility) {
            let outcome = estimator.runRollingInference(
                rawOpticalWindow: rawSlice,
                referenceBPM: refBPM,
                nsqi: currentNSQI
            )

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isRunningVascularML = false
                guard self.isAcceptingFrames, self.isFingerPresent else { return }

                switch outcome {
                case .skippedOverPressed(let q):
                    // 独立 MQI 防重按拦截：提示用户轻触，绝不污染 CoreML 收敛历史，也不中断心率显示
                    self.overPressedSkippedCount += 1
                    self.isFingerOverPressed = true
                    self.morphologyQuality = q.mqiScore
                    self.lastPeakIndex = q.peakIndex
                    self.lastTop80Width = q.top80Width

                case .skippedInsufficientSignal:
                    break

                case .predicted(let update):
                    self.isFingerOverPressed = false
                    self.lastSelectedChannel = chosenChannel
                    self.lastMLUpdate = update
                    self.mlSampleCount = update.sampleCount
                    self.mlRecentSpread = update.recentSpread
                    self.morphologyQuality = update.quality.mqiScore
                    self.lastPeakIndex = update.quality.peakIndex
                    self.lastTop80Width = update.quality.top80Width

                    if let prevAge = self.cachedPreviousVascularAge {
                        self.vascularAge = prevAge * 0.45 + update.medianVascularAge * 0.55
                    } else {
                        self.vascularAge = update.medianVascularAge
                    }

                    if update.isConverged && !self.isVascularAgeConverged {
                        self.isVascularAgeConverged = true
                    }
                    if self.isVascularAgeConverged {
                        self.applyCurrentMappingToBridge()
                    }
                }
            }
        }
    }

    private func applyCurrentMappingToBridge() {
        let mapping = parameterMapper.map(
            vascularAge: vascularAge,
            chronologicalAge: userChronologicalAge,
            isConverged: isVascularAgeConverged
        )
        activeVisualTier = mapping.tier
        activeAgeGap = mapping.ageGap
        pushVisualMappingToBridge(mapping)
    }

    private func pushVisualMappingToBridge(_ mapping: VascularParameterMapper.VisualMapping) {
        renderBridge.update {
            $0.visualTier = mapping.normalizedTier
            $0.wallRoughness = mapping.wallRoughness
            $0.bulgeAmplitude = mapping.bulgeAmplitude
            $0.vesselCurvature = mapping.vesselCurvature
        }
    }

    // MARK: - Window Validation

    private func triggerWindowValidation(forLocking: Bool) {
        guard !isAnalyzingWindow else { return }
        isAnalyzingWindow = true

        let windowSize = min(180, greenValues.count)
        let recentGreen = Array(greenValues.suffix(windowSize))
        let recentRed = Array(redValues.suffix(windowSize))
        let pi = perfusionIndex
        let prevBPM = previousValidatedBPM
        let analyzer = dspAnalyzer

        Task.detached(priority: .userInitiated) {
            let result = analyzer.evaluateWindow(
                greenValues: recentGreen,
                redValues: recentRed,
                perfusionIndex: pi
            )

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isAnalyzingWindow = false
                guard self.isAcceptingFrames, self.isFingerPresent else { return }

                guard let res = result else {
                    self.handleInvalidWindow(forLocking: forLocking)
                    return
                }

                let stableBPM = prevBPM.map { abs(res.bpm - $0) <= 24.0 } ?? true
                guard stableBPM else {
                    self.handleInvalidWindow(forLocking: forLocking)
                    return
                }

                self.previousValidatedBPM = res.bpm
                if let oldBPM = self.currentBPM {
                    self.currentBPM = oldBPM * 0.65 + res.bpm * 0.35
                } else {
                    self.currentBPM = res.bpm
                }

                if let hrv = res.rmssd, hrv >= 10 && hrv <= 180 {
                    if let oldHRV = self.currentHRV {
                        self.currentHRV = oldHRV * 0.70 + hrv * 0.30
                    } else {
                        self.currentHRV = hrv
                    }
                }

                self.nsqi = res.nsqi
                self.snr = res.snr
                self.signalLevel = Self.mapSignalBars(nsqi: res.nsqi)
                self.flowLabel = res.rrConsistency >= 0.58 ? AppStrings.Home.rhythmSteady : AppStrings.Home.rhythmVarying

                if forLocking {
                    let highConfidence = res.nsqi >= 0.42 && res.snr >= 1.2 && res.peaksCount >= 4
                    self.consecutiveValidWindows += highConfidence ? 2 : 1
                    self.consecutiveInvalidWindows = 0

                    if self.consecutiveValidWindows >= 2 {
                        self.lockPPGSignal()
                    }
                } else {
                    self.consecutiveInvalidWindows = 0
                    if self.pipelinePhase == .weakSignal {
                        self.pipelinePhase = .recording
                    }
                }
            }
        }
    }

    private func handleInvalidWindow(forLocking: Bool) {
        if forLocking {
            consecutiveValidWindows = max(0, consecutiveValidWindows - 1)
            consecutiveInvalidWindows += 1
            if consecutiveInvalidWindows >= 8 {
                consecutiveInvalidWindows = 0
                previousValidatedBPM = nil
                if greenValues.count > 90 {
                    greenValues = Array(greenValues.suffix(90))
                    redValues = Array(redValues.suffix(90))
                }
            }
        } else {
            consecutiveInvalidWindows += 1
            if consecutiveInvalidWindows >= 2 && pipelinePhase == .recording {
                pipelinePhase = .weakSignal
                signalLevel = 1
                flowLabel = AppStrings.Scan.holdStill
            }
        }
    }

    private func lockPPGSignal() {
        guard pipelinePhase == .acquiring else { return }
        pipelinePhase = .lockedReady
        isHardwareLocked = true
        onRequestHardwareLock?()
        onPPGLocked?()
    }

    private func completeCurrentReading() {
        // 严格遵守模型自身的收敛判断：删除绕过收敛门控的强制赋值逻辑
        let converged = isVascularAgeConverged
        let effectiveAge: Double? = converged ? vascularAge : nil

        let mapping = parameterMapper.map(
            vascularAge: effectiveAge,
            chronologicalAge: userChronologicalAge,
            isConverged: converged
        )

        let trace = lastMLUpdate ?? vascularAgeEstimator.lastEstimateUpdate
        let elapsedSeconds: Double = {
            if let start = recordingStartTimestamp, lastFrameTimestamp >= start {
                return lastFrameTimestamp - start
            }
            return targetRecordDuration
        }()

        let isoFormatter = ISO8601DateFormatter()
        let diagnostic = ScanDiagnosticExport(
            timestampISO8601: isoFormatter.string(from: Date()),
            readingIndex: activeReadingIndex,
            measurementDurationSeconds: elapsedSeconds,
            samplingRateHz: samplingRate,
            bpm: currentBPM ?? 0.0,
            hrv: currentHRV,
            nsqi: nsqi,
            snr: snr,
            userChronologicalAge: userChronologicalAge,
            selectedChannel: lastSelectedChannel,
            beatsUsed: trace?.beatsUsed ?? 0,
            input100: trace?.input100 ?? [],
            rawModelOutput: trace?.rawModelOutput,
            clampedAge: trace?.clampedAge,
            medianVascularAge: trace?.medianVascularAge,
            sampleCount: trace?.sampleCount ?? mlSampleCount,
            recentSpread: trace?.recentSpread ?? mlRecentSpread,
            morphologyQuality: trace?.quality.mqiScore ?? (morphologyQuality > 0 ? morphologyQuality : nil),
            peakIndex: trace?.quality.peakIndex ?? (lastPeakIndex > 0 ? lastPeakIndex : nil),
            top80Width: trace?.quality.top80Width ?? (lastTop80Width > 0 ? lastTop80Width : nil),
            overPressedSkippedWindows: overPressedSkippedCount,
            isConverged: converged,
            predictionsHistory: trace?.predictionsHistory ?? [],
            rawGreen: greenValues,
            rawRed: redValues
        )

        let snapshot = VascularReadingSnapshot(
            id: UUID(),
            readingIndex: activeReadingIndex,
            timestamp: Date(),
            bpm: currentBPM ?? 72.0,
            hrv: currentHRV,
            vascularAge: effectiveAge,
            isVascularAgeConverged: converged,
            visualMapping: mapping,
            nsqi: max(nsqi, 0.35),
            snr: snr,
            flowLabel: flowLabel == "--" ? AppStrings.Home.rhythmSteady : flowLabel,
            diagnosticExport: diagnostic
        )

        // Phase 7A: 停止探针并生成版本化 .json.gz + SHA-256 归档
        finalizePhase7AArchive()

        isAcceptingFrames = false
        pipelinePhase = .readingDone
        recordingProgress = 1.0
        onReadingCompleted?(snapshot)
    }

    private func finalizePhase7AArchive() {
        guard let cam = cameraEngineForDiagnostics else { return }
        cam.diagnosticsRecorder.stopRecording()
        motionRecorder.stop()
        SystemTelemetryMonitor.shared.stop()

        let nowUptime = ProcessInfo.processInfo.systemUptime
        let cooldownSec: Double? = lastCompletedScanTimestamp.map { max(0.0, nowUptime - $0) }
        lastCompletedScanTimestamp = nowUptime
        phase7ATrialIndex += 1

        let camSnap = cam.diagnosticsRecorder.snapshot()
        latestRecordedCameraFrames = camSnap.frames
        let motionSnap = motionRecorder.snapshot()
        let telSnap = SystemTelemetryMonitor.shared.snapshot()
        let anchor = cam.clockSync.snapshotAnchor()

        // Phase 7B: 基于真实 PTS 均匀重采样 -> 动态最优质量选窗 -> 双轨 IBI/RMSSD/Poincaré -> 独立 VPG/APG
        var p7bResult: Phase7BAnalysisResult? = nil
        if let uniformSig = PPGSignalResampler.resampleToUniformGrid(frames: camSnap.frames, targetHz: 60.0) {
            let optWin = PPGSignalResampler.selectOptimalQualityWindow(signal: uniformSig, imuSamples: motionSnap.samples)
            let varRes = PPGVariabilityAnalyzer.analyze(signal: uniformSig, imuSamples: motionSnap.samples)
            let morphRes = PPGDerivativeMorphologyAnalyzer.analyze(
                signal: uniformSig,
                optimalWindow: optWin,
                peakTimesSec: varRes.peakTimesSec,
                measurementSite: Phase7ADiagnosticArchive.defaultMeasurementSite
            )
            p7bResult = Phase7BAnalysisResult(optimalWindow: optWin, variability: varRes, morphology: morphRes)
        }
        latestPhase7BResult = p7bResult

        #if DEBUG
        let payload = Phase7ADiagnosticArchive.Payload(
            schemaVersion: Phase7ADiagnosticArchive.schemaVersion,
            algorithmVersion: Phase7ADiagnosticArchive.algorithmVersion,
            createdISO8601: ISO8601DateFormatter().string(from: Date()),
            deviceModel: Phase7ADiagnosticArchive.hardwareDeviceModel(),
            iosVersion: UIDevice.current.systemVersion,
            measurementSite: Phase7ADiagnosticArchive.defaultMeasurementSite,
            supportedSites: Phase7ADiagnosticArchive.supportedSites,
            targetFPS: cam.activeTargetFPS,
            trialIndex: phase7ATrialIndex,
            preScanThermalState: preScanThermalState,
            postScanThermalState: SystemTelemetryMonitor.thermalStateString(),
            cooldownSecondsSinceLastScan: cooldownSec,
            legacyBPM: currentBPM,
            legacyHRV: currentHRV,
            legacyNSQI: nsqi,
            legacySNR: snr,
            clockAnchor: anchor,
            frameRateSummary: camSnap.summary,
            motionSummary: motionSnap.summary,
            gpuTimingSummary: telSnap.gpuSummary,
            cameraFrames: camSnap.frames,
            imuSamples: motionSnap.samples,
            telemetrySamples: telSnap.samples,
            phase7bAnalysis: p7bResult
        )

        // Encode & GZIP compress asynchronously off MainActor so 100% completion NEVER freezes UI
        Task.detached(priority: .utility) { [weak self] in
            if let saved = Phase7ADiagnosticArchive.saveCompressedArchive(payload) {
                await MainActor.run { [weak self] in
                    self?.latestPhase7AArchiveURL = saved.fileURL
                    self?.latestPhase7ASHA256 = saved.sha256Hex
                }
            }
        }
        #endif
    }

    private func handlePhysicalFingerRemoved() {
        cameraEngineForDiagnostics?.diagnosticsRecorder.stopRecording()
        motionRecorder.stop()
        SystemTelemetryMonitor.shared.stop()
        latestPhase7BResult = nil
        latestRecordedCameraFrames.removeAll(keepingCapacity: false)
        resetBuffersOnly()
        pipelinePhase = .idle

        // 若没有上一轮缓存，则回到中性态；若有 R1 缓存则保持 R1 视觉档位供续测 R2
        if let cached = cachedPreviousMapping {
            pushVisualMappingToBridge(cached)
        } else {
            activeVisualTier = .balanced
            activeAgeGap = nil
            vascularAge = nil
            isVascularAgeConverged = false
            pushVisualMappingToBridge(VascularParameterMapper.neutralBaseline)
        }

        if isHardwareLocked {
            isHardwareLocked = false
            onRequestHardwareUnlock?()
        }

        onFingerRemoved?()
    }

    private func resetBuffersOnly() {
        warmupCount = 0
        lockedFrameCount = 0
        consecutiveValidWindows = 0
        consecutiveInvalidWindows = 0
        recordingStartTimestamp = nil
        previousValidatedBPM = nil
        isAnalyzingWindow = false
        isRunningVascularML = false
        lastMLUpdate = nil
        lastSelectedChannel = "red"
        activeLiveChannel = .red
        isLiveChannelLocked = false
        warmupGreenSum = 0.0
        warmupRedSum = 0.0
        channelDistressFrames = 0

        greenValues.removeAll(keepingCapacity: true)
        redValues.removeAll(keepingCapacity: true)
        dcBuffer.removeAll(keepingCapacity: true)
        causalFilter.reset()
        vascularAgeEstimator.reset()
        renderBridge.resetWaveSamples()

        recordingProgress = 0.0
        currentBPM = nil
        currentHRV = nil
        flowLabel = "--"
        signalLevel = 1
        nsqi = 0.0
        snr = 0.0
        mlSampleCount = 0
        mlRecentSpread = 0.0
        isFingerOverPressed = false
        morphologyQuality = 0.0
        lastPeakIndex = 0
        lastTop80Width = 0
        overPressedSkippedCount = 0
    }

    private func sampleForLockedChannel(rMean: Double, gMean: Double) -> Double {
        if isLiveChannelLocked {
            return activeLiveChannel == .green ? gMean : rMean
        }
        return (gMean >= 16.0 || (rMean >= 246.0 && gMean >= 6.0)) ? gMean : rMean
    }

    private static func mapSignalBars(nsqi: Double) -> Int {
        if nsqi >= 0.68 { return 4 }
        if nsqi >= 0.48 { return 3 }
        if nsqi >= 0.30 { return 2 }
        return 1
    }
}

// MARK: - Background Thread-Safe PPG Window Analyzer

final class PPGWindowAnalyzer: Sendable {

    struct WindowResult: Sendable {
        let bpm: Double
        let rmssd: Double?
        let peaksCount: Int
        let snr: Double
        let nsqi: Double
        let rrConsistency: Double
    }

    private let samplingRate = 30.0
    private let bandpassLowHz = 0.55
    private let bandpassHighHz = 3.30
    private let minHeartRate = 42.0
    private let maxHeartRate = 190.0

    func evaluateWindow(greenValues: [Double], redValues: [Double], perfusionIndex: Double) -> WindowResult? {
        let gRes = evaluateChannel(greenValues, perfusionIndex: perfusionIndex)
        if !redValues.isEmpty && redValues.count == greenValues.count {
            let rRes = evaluateChannel(redValues, perfusionIndex: perfusionIndex)
            switch (gRes, rRes) {
            case (let g?, let r?): return r.nsqi > g.nsqi * 1.05 ? r : g
            case (let g?, nil):    return g
            case (nil, let r?):    return r
            case (nil, nil):       return nil
            }
        }
        return gRes
    }

    private func evaluateChannel(_ raw: [Double], perfusionIndex: Double) -> WindowResult? {
        guard raw.count >= 105 else { return nil }
        let signal = preprocessPPG(raw)
        guard signal.count >= 105 else { return nil }

        let acBPM = estimateBPMByAutocorrelation(signal)
        let centered = removeMean(signal)
        let spectrum = computeSpectrum(centered)
        let fftBPM = estimateBPMFromSpectrum(spectrum)
        let peaks = detectValidatedPeaks(signal)
        guard peaks.count >= 3 else { return nil }

        let peakBPM = calculateHeartRate(peaks: peaks)

        var candidates: [Double] = []
        if let ac = acBPM, ac.isFinite { candidates.append(ac) }
        if let fft = fftBPM, fft.isFinite { candidates.append(fft) }
        if peakBPM.isFinite && peakBPM >= minHeartRate && peakBPM <= maxHeartRate {
            candidates.append(peakBPM)
        }
        guard candidates.count >= 2 else { return nil }

        let consensusBPM: Double
        if candidates.count == 3 {
            let med = median(candidates)
            let close = candidates.filter { abs($0 - med) <= 12.0 }
            guard close.count >= 2 else { return nil }
            consensusBPM = close.reduce(0, +) / Double(close.count)
        } else {
            guard abs(candidates[0] - candidates[1]) <= 12.0 else { return nil }
            consensusBPM = (candidates[0] + candidates[1]) * 0.5
        }

        let rr = calculateRRIntervals(peaks: peaks)
        guard rr.count >= 2 else { return nil }

        let rrConsistency = calculateRRConsistency(rr)
        let periodicity = calculatePeriodicity(rr)
        let peakQuality = calculatePeakQuality(peaks: peaks, signal: signal)
        let snr = calculateSNR(spectrum: spectrum, referenceBPM: consensusBPM)
        let normSNR = min(1.0, max(0.0, (snr + 5.0) / 18.0))
        let normPI = min(1.0, max(0.15, perfusionIndex / 2.0))

        let nsqi = periodicity * 0.30
                 + rrConsistency * 0.25
                 + peakQuality * 0.20
                 + normSNR * 0.15
                 + normPI * 0.10

        guard consensusBPM >= minHeartRate,
              consensusBPM <= maxHeartRate,
              periodicity >= 0.28,
              rrConsistency >= 0.28,
              snr >= -1.5,
              nsqi >= 0.24 else {
            return nil
        }

        let rmssd = calculateRMSSD(peaks: peaks)
        return WindowResult(
            bpm: consensusBPM,
            rmssd: rmssd > 0 ? rmssd : nil,
            peaksCount: peaks.count,
            snr: snr,
            nsqi: nsqi,
            rrConsistency: rrConsistency
        )
    }

    private func preprocessPPG(_ raw: [Double]) -> [Double] {
        guard raw.count >= 30 else { return [] }
        let sanitized = raw.map { $0.isFinite ? -$0 : 0 }
        let detrended = detrendMovingBaseline(sanitized, windowSize: Int(samplingRate * 1.2))
        let despiked = suppressOutliers(detrended)
        let bandPassed = bandPassFilter(despiked)
        let smoothed = movingAverage(bandPassed, windowSize: 3)
        return normalize(smoothed)
    }

    private func detrendMovingBaseline(_ signal: [Double], windowSize: Int) -> [Double] {
        let n = signal.count
        guard n > 4, windowSize > 2 else { return signal }
        let half = windowSize / 2
        var out = [Double](repeating: 0, count: n)
        var sum = 0.0, start = 0, end = min(n - 1, half)
        for j in start...end { sum += signal[j] }
        for i in 0..<n {
            let tStart = max(0, i - half)
            let tEnd = min(n - 1, i + half)
            while start < tStart { sum -= signal[start]; start += 1 }
            while end < tEnd { end += 1; sum += signal[end] }
            out[i] = signal[i] - sum / Double(end - start + 1)
        }
        return out
    }

    private func suppressOutliers(_ signal: [Double]) -> [Double] {
        guard signal.count >= 10 else { return signal }
        let med = median(signal)
        let mad = median(signal.map { abs($0 - med) })
        let limit = 3.5 * max(1.4826 * mad, 1e-5)
        return signal.map { v in
            let d = v - med
            return abs(d) <= limit ? v : med + (d > 0 ? limit : -limit)
        }
    }

    private struct Coeffs { let b0, b1, b2, a1, a2: Double }

    private func bandPassFilter(_ signal: [Double]) -> [Double] {
        guard signal.count >= 30 else { return [] }
        let padLen = min(Int(samplingRate * 1.5), signal.count / 3)
        let padded = Array(signal.prefix(padLen).reversed()) + signal + Array(signal.suffix(padLen).reversed())
        let hp = zeroPhase(padded, coeffs: makeHighPass(cutoff: bandpassLowHz))
        let bp = zeroPhase(hp, coeffs: makeLowPass(cutoff: bandpassHighHz))
        let end = padLen + signal.count
        guard end <= bp.count else { return bp }
        return Array(bp[padLen..<end])
    }

    private func makeLowPass(cutoff: Double) -> Coeffs {
        let w = 2.0 * Double.pi * cutoff / samplingRate
        let a = sin(w) / (2.0 * 0.70710678)
        let c = cos(w)
        let a0 = 1.0 + a
        return Coeffs(b0: ((1 - c) / 2) / a0, b1: (1 - c) / a0, b2: ((1 - c) / 2) / a0, a1: (-2 * c) / a0, a2: (1 - a) / a0)
    }

    private func makeHighPass(cutoff: Double) -> Coeffs {
        let w = 2.0 * Double.pi * cutoff / samplingRate
        let a = sin(w) / (2.0 * 0.70710678)
        let c = cos(w)
        let a0 = 1.0 + a
        return Coeffs(b0: ((1 + c) / 2) / a0, b1: -(1 + c) / a0, b2: ((1 + c) / 2) / a0, a1: (-2 * c) / a0, a2: (1 - a) / a0)
    }

    private func zeroPhase(_ s: [Double], coeffs c: Coeffs) -> [Double] {
        var fwd = [Double](repeating: 0, count: s.count)
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        for i in s.indices {
            let x = s[i]
            let y = c.b0 * x + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            fwd[i] = y
        }
        var rev = [Double](repeating: 0, count: s.count)
        x1 = 0; x2 = 0; y1 = 0; y2 = 0
        for i in (0..<s.count).reversed() {
            let x = fwd[i]
            let y = c.b0 * x + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            rev[i] = y
        }
        return rev
    }

    private func movingAverage(_ signal: [Double], windowSize: Int) -> [Double] {
        guard windowSize > 1, signal.count > windowSize else { return signal }
        var res = [Double](repeating: 0, count: signal.count)
        var sum = 0.0
        for i in signal.indices {
            sum += signal[i]
            if i - windowSize >= 0 { sum -= signal[i - windowSize] }
            let count = i - max(0, i - windowSize + 1) + 1
            res[i] = sum / Double(count)
        }
        return res
    }

    private func normalize(_ signal: [Double]) -> [Double] {
        guard !signal.isEmpty else { return [] }
        let m = signal.reduce(0, +) / Double(signal.count)
        let v = signal.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(signal.count)
        let sd = sqrt(max(v, 1e-12))
        return signal.map { ($0 - m) / sd }
    }

    private func estimateBPMByAutocorrelation(_ signal: [Double]) -> Double? {
        guard signal.count >= 90 else { return nil }
        let minLag = Int(floor(samplingRate * 60.0 / maxHeartRate))
        let maxLag = min(Int(ceil(samplingRate * 60.0 / minHeartRate)), signal.count / 2)
        guard minLag > 0, minLag <= maxLag else { return nil }
        let centered = removeMean(signal)
        var bestLag = 0
        var bestCorr = -Double.infinity

        centered.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            let count = centered.count
            for lag in minLag...maxLag {
                let limit = count - lag
                var xy = 0.0, xx = 0.0, yy = 0.0
                vDSP_dotprD(base, 1, base + lag, 1, &xy, vDSP_Length(limit))
                vDSP_svesqD(base, 1, &xx, vDSP_Length(limit))
                vDSP_svesqD(base + lag, 1, &yy, vDSP_Length(limit))
                let den = sqrt(xx * yy)
                guard den > 1e-12 else { continue }
                let r = xy / den
                if r > bestCorr { bestCorr = r; bestLag = lag }
            }
        }
        guard bestLag > 0, bestCorr >= 0.25 else { return nil }
        // Harmonic guard: if 2x lag (half HR) is within 86% of bestCorr, prefer the true fundamental
        let doubleLag = bestLag * 2
        if doubleLag <= maxLag {
            var dCorr = -Double.infinity
            centered.withUnsafeBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                let limit = centered.count - doubleLag
                var xy = 0.0, xx = 0.0, yy = 0.0
                vDSP_dotprD(base, 1, base + doubleLag, 1, &xy, vDSP_Length(limit))
                vDSP_svesqD(base, 1, &xx, vDSP_Length(limit))
                vDSP_svesqD(base + doubleLag, 1, &yy, vDSP_Length(limit))
                let den = sqrt(xx * yy)
                if den > 1e-12 { dCorr = xy / den }
            }
            if dCorr >= bestCorr * 0.86 {
                bestLag = doubleLag
            }
        }
        let bpm = 60.0 * samplingRate / Double(bestLag)
        return (bpm >= minHeartRate && bpm <= maxHeartRate) ? bpm : nil
    }

    private struct Spectrum {
        let frequencies: [Double]
        let powers: [Double]
        let sampleCount: Int
        let meanSquare: Double
    }

    /// Phase 5: 2048 点 vDSP 硬件加速实数 FFT + Hann 窗（频率分辨率 0.0146 Hz，耗时较手写 DFT 降低 >95%）
    private func computeSpectrum(_ centered: [Double]) -> Spectrum {
        let n = centered.count
        guard n > 0 else {
            return Spectrum(frequencies: [], powers: [], sampleCount: 0, meanSquare: 0)
        }

        var sumSq = 0.0
        vDSP_svesqD(centered, 1, &sumSq, vDSP_Length(n))
        let meanSq = sumSq / Double(n)

        let log2n: vDSP_Length = 11 // 2^11 = 2048 点零填充 FFT
        let fftSize = 1 << Int(log2n)
        let halfSize = fftSize / 2

        guard let fftSetup = vDSP_create_fftsetupD(log2n, FFTRadix(kFFTRadix2)) else {
            return Spectrum(frequencies: [], powers: [], sampleCount: n, meanSquare: meanSq)
        }
        defer { vDSP_destroy_fftsetupD(fftSetup) }

        // 应用 Hann 窗抑制频谱泄漏，并零填充至 2048 点
        var window = [Double](repeating: 0.0, count: n)
        vDSP_hann_windowD(&window, vDSP_Length(n), Int32(vDSP_HANN_NORM))

        var padded = [Double](repeating: 0.0, count: fftSize)
        vDSP_vmulD(centered, 1, window, 1, &padded, 1, vDSP_Length(n))

        var realPart = [Double](repeating: 0.0, count: halfSize)
        var imagPart = [Double](repeating: 0.0, count: halfSize)
        var magnitudesSq = [Double](repeating: 0.0, count: halfSize)

        realPart.withUnsafeMutableBufferPointer { rBuf in
            imagPart.withUnsafeMutableBufferPointer { iBuf in
                var split = DSPDoubleSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                padded.withUnsafeBufferPointer { pBuf in
                    pBuf.baseAddress!.withMemoryRebound(to: DSPDoubleComplex.self, capacity: halfSize) { cPtr in
                        vDSP_ctozD(cPtr, 2, &split, 1, vDSP_Length(halfSize))
                    }
                }
                vDSP_fft_zripD(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmagsD(&split, 1, &magnitudesSq, 1, vDSP_Length(halfSize))
            }
        }

        // 仅提取生理心率带通频段 [0.55, 3.30] Hz
        let binHz = samplingRate / Double(fftSize)
        let minBin = max(1, Int(floor(bandpassLowHz / binHz)))
        let maxBin = min(halfSize - 1, Int(ceil(bandpassHighHz / binHz)))

        var freqs: [Double] = []
        var powers: [Double] = []
        if minBin <= maxBin {
            freqs.reserveCapacity(maxBin - minBin + 1)
            powers.reserveCapacity(maxBin - minBin + 1)
            for k in minBin...maxBin {
                freqs.append(Double(k) * binHz)
                // vDSP_fft_zripD 输出幅值带 2x 缩放，平方后除以 4 还原真实功率谱
                powers.append(magnitudesSq[k] * 0.25)
            }
        }

        return Spectrum(frequencies: freqs, powers: powers, sampleCount: n, meanSquare: meanSq)
    }

    private func estimateBPMFromSpectrum(_ s: Spectrum) -> Double? {
        guard s.sampleCount >= 90, !s.powers.isEmpty else { return nil }
        var bestIdx = 0, bestP = -Double.infinity, totalP = 0.0
        for i in s.powers.indices {
            totalP += s.powers[i]
            if s.powers[i] > bestP { bestP = s.powers[i]; bestIdx = i }
        }
        guard totalP > 0, (bestP / totalP) >= 0.055 else { return nil }
        let bpm = s.frequencies[bestIdx] * 60.0
        return (bpm >= minHeartRate && bpm <= maxHeartRate) ? bpm : nil
    }

    private func calculateSNR(spectrum: Spectrum, referenceBPM: Double) -> Double {
        guard spectrum.sampleCount >= 60, spectrum.meanSquare > 1e-12 else { return -20 }
        let hf = referenceBPM / 60.0
        var sigP = 0.0, noiseP = 0.0
        for i in spectrum.frequencies.indices {
            let p = spectrum.powers[i] / Double(spectrum.sampleCount)
            if abs(spectrum.frequencies[i] - hf) <= 0.18 { sigP += p } else { noiseP += p }
        }
        guard sigP > 0 else { return -20 }
        noiseP = max(noiseP, spectrum.meanSquare * 0.001)
        return 10.0 * log10(max(sigP / noiseP, 1e-6))
    }

    private func detectValidatedPeaks(_ signal: [Double]) -> [Int] {
        guard signal.count >= 60 else { return [] }
        let m = signal.reduce(0, +) / Double(signal.count)
        let std = sqrt(max(signal.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(signal.count), 1e-12))
        let med = median(signal)
        let mad = median(signal.map { abs($0 - med) })
        let scale = max(1.4826 * mad, std * 0.35, 1e-6)
        let threshold = med + scale * 0.22
        let minDist = Int(floor(samplingRate * 60.0 / maxHeartRate))
        let radius = max(2, Int(round(samplingRate * 0.10)))

        var candidates: [Int] = []
        if signal.count > radius * 2 {
            for i in radius..<(signal.count - radius) {
                let v = signal[i]
                guard v >= threshold else { continue }
                let s = i - radius, e = i + radius
                guard v >= signal[s...e].max() ?? v else { continue }
                let prom = v - max(signal[s...i].min() ?? v, signal[i...e].min() ?? v)
                guard prom >= scale * 0.14 else { continue }
                if let prev = candidates.last, i - prev < minDist {
                    if v > signal[prev] { candidates.removeLast(); candidates.append(i) }
                    continue
                }
                candidates.append(i)
            }
        }
        return rejectImplausibleRR(candidates)
    }

    private func rejectImplausibleRR(_ peaks: [Int]) -> [Int] {
        guard peaks.count >= 3 else { return peaks }
        let minRR = 60.0 / maxHeartRate, maxRR = 60.0 / minHeartRate
        var valid = [peaks[0]]
        for i in 1..<peaks.count {
            let iv = Double(peaks[i] - peaks[i - 1]) / samplingRate
            if iv >= minRR && iv <= maxRR { valid.append(peaks[i]) }
        }
        let rr = calculateRRIntervals(peaks: valid)
        guard rr.count >= 2 else { return valid }
        let medRR = median(rr)
        guard medRR > 0 else { return valid }
        var cleaned = [valid[0]]
        for i in 1..<valid.count {
            let iv = Double(valid[i] - valid[i - 1]) / samplingRate
            if abs(iv - medRR) / medRR <= 0.40 {
                cleaned.append(valid[i])
            }
        }
        return cleaned
    }

    private func calculateRRIntervals(peaks: [Int]) -> [Double] {
        guard peaks.count >= 2 else { return [] }
        var ivs: [Double] = []
        for i in 1..<peaks.count {
            let iv = Double(peaks[i] - peaks[i - 1]) / samplingRate
            let bpm = 60.0 / iv
            if bpm >= minHeartRate && bpm <= maxHeartRate { ivs.append(iv) }
        }
        return ivs
    }

    private func calculateHeartRate(peaks: [Int]) -> Double {
        let ivs = calculateRRIntervals(peaks: peaks)
        guard !ivs.isEmpty else { return 0 }
        let med = median(ivs)
        return med > 0 ? min(maxHeartRate, max(minHeartRate, 60.0 / med)) : 0
    }

    private func calculateRRConsistency(_ rr: [Double]) -> Double {
        guard rr.count >= 2 else { return 0 }
        let med = median(rr)
        guard med > 0 else { return 0 }
        let madRel = median(rr.map { abs($0 - med) / med })
        return min(1.0, max(0.0, 1.0 - madRel * 2.6))
    }

    private func calculatePeriodicity(_ rr: [Double]) -> Double {
        guard rr.count >= 2 else { return 0 }
        let med = median(rr)
        guard med > 0 else { return 0 }
        let meanDev = rr.map { abs($0 - med) / med }.reduce(0, +) / Double(rr.count)
        return min(1.0, max(0.0, 1.0 - meanDev * 2.2))
    }

    private func calculatePeakQuality(peaks: [Int], signal: [Double]) -> Double {
        guard !peaks.isEmpty else { return 0 }
        let med = median(signal)
        let scale = max(1.4826 * median(signal.map { abs($0 - med) }), 1e-6)
        var scores: [Double] = []
        let win = Int(samplingRate * 0.20)
        for p in peaks where p >= 3 && p < signal.count - 3 {
            let s = max(0, p - win), e = min(signal.count - 1, p + win)
            let sur = Array(signal[s..<p]) + Array(signal[(p + 1)...e])
            guard !sur.isEmpty else { continue }
            let prom = (signal[p] - median(sur)) / scale
            scores.append(min(1.0, max(0.0, prom / 2.5)))
        }
        return scores.isEmpty ? 0 : scores.reduce(0, +) / Double(scores.count)
    }

    private func calculateRMSSD(peaks: [Int]) -> Double {
        guard peaks.count >= 3 else { return 0 }
        var rrMs: [Double] = []
        for i in 1..<peaks.count {
            let ms = Double(peaks[i] - peaks[i - 1]) * 1000.0 / samplingRate
            if ms >= 300 && ms <= 2000 { rrMs.append(ms) }
        }
        guard rrMs.count >= 3 else { return 0 }
        let med = median(rrMs)
        let clean = rrMs.filter { abs($0 - med) / med <= 0.30 }
        guard clean.count >= 3 else { return 0 }
        var sqDiffs: [Double] = []
        for i in 1..<clean.count {
            let d = clean[i] - clean[i - 1]
            if abs(d) <= 350 { sqDiffs.append(d * d) }
        }
        guard !sqDiffs.isEmpty else { return 0 }
        return sqrt(sqDiffs.reduce(0, +) / Double(sqDiffs.count))
    }

    private func removeMean(_ s: [Double]) -> [Double] {
        guard !s.isEmpty else { return [] }
        var m = 0.0
        vDSP_meanvD(s, 1, &m, vDSP_Length(s.count))
        var negM = -m
        var out = [Double](repeating: 0, count: s.count)
        vDSP_vsaddD(s, 1, &negM, &out, 1, vDSP_Length(s.count))
        return out
    }

    private func median(_ v: [Double]) -> Double {
        guard !v.isEmpty else { return 0 }
        let s = v.sorted()
        return s.count % 2 == 0 ? (s[s.count / 2 - 1] + s[s.count / 2]) * 0.5 : s[s.count / 2]
    }
}
