import SwiftUI
import UIKit
import Metal
import AVFoundation

#if DEBUG
/// Lightweight in-memory handoff so Phase 7B DSP verification & `.json.gz` archive sharing
/// remain accessible in HomeView's "Full Report" sheet after VascularScanView auto-returns to Home.
@MainActor
final class HBLDebugLatestArchiveStore {
    static let shared = HBLDebugLatestArchiveStore()
    var recordID: UUID?
    var archiveURL: URL?
    var sha256: String?
    var phase7BResult: Phase7BAnalysisResult?
}
#endif

/// Full-Screen Optical Fingertip Pulse Scanner (Phase 5 Hardened).
/// - Unlit dark LCD standby -> instant olive-green backlit wake-up with tactile snap when fingertip seals lens.
/// - 10-segment LCD progress bar + debounced tactile alerts for finger lift / over-pressure.
/// - At 100%, waits cleanly for Phase 7B optimal-window refinement (0.85s hard cap) and auto-returns to Home.
/// - Power Off button cancels all in-flight tasks immediately and NEVER triggers a phantom save or paper print.
struct VascularScanView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    /// Unified completed scan output contract (preferred).
    var onScanCompleted: ((CompletedScanBundle) -> Void)? = nil
    /// Legacy callback preserved for backward compatibility.
    var onReport: ((VascularScanReport, [Float], [Float], [Float], CardioABPMetrics?) -> Void)? = nil
    /// Called automatically when progress finishes cleanly and returns to Home.
    var onExit: (() -> Void)? = nil
    /// Called strictly when the user cancels via the top-right Power Off button (zero phantom print).
    var onCancel: (() -> Void)? = nil

    @ObservedObject private var profileStore = HBLUserProfileStore.shared

    private let metalDevice: MTLDevice?
    private let renderBridge: VascularRenderStateBridge
    @StateObject private var cameraEngine: ZeroCopyCameraEngine
    @StateObject private var ppgProcessor: RealtimePPGProcessor
    @StateObject private var coordinator: ScanFlowCoordinator
    @StateObject private var cardioMonitor: CardioMonitorViewModel
    @StateObject private var thermalGuard = ThermalGuard()

    // #if DEBUG QA controls (accessible via long-press on the Power button)
    @State private var showDebugPanel = false
    @State private var simulatedFinger = false
    @State private var selectedTier: VascularVisualTier = .balanced
    @State private var mockBPM: Double = 73
    @State private var mockVascularAge: Double = 48
    @State private var torchEnabled = true

    // Lifecycle & cancel-safety guards (prevents phantom saves on Power Off or rapid consecutive runs)
    @State private var didDispatchReportForCurrentRun = false
    @State private var isCancelledByUser = false
    @State private var refinementTask: Task<Void, Never>? = nil
    @State private var finalizeTask: Task<Void, Never>? = nil
    @State private var cameraAuthStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)

    // Tactile feedback pacing
    @State private var lastProgressMilestone: Int = 0
    @State private var lastGuidanceHapticDate: Date = .distantPast

    init(
        onScanCompleted: ((CompletedScanBundle) -> Void)? = nil,
        onReport: ((VascularScanReport, [Float], [Float], [Float], CardioABPMetrics?) -> Void)? = nil,
        onExit: (() -> Void)? = nil,
        onCancel: (() -> Void)? = nil
    ) {
        self.onScanCompleted = onScanCompleted
        self.onReport = onReport
        self.onExit = onExit
        self.onCancel = onCancel

        let dev = MTLCreateSystemDefaultDevice()
        let bridge = VascularRenderStateBridge()
        let camera = ZeroCopyCameraEngine(device: dev)
        let processor = RealtimePPGProcessor(renderBridge: bridge)
        let flow = ScanFlowCoordinator(
            processor: processor,
            renderBridge: bridge
        )

        self.metalDevice = dev
        self.renderBridge = bridge
        _cameraEngine = StateObject(wrappedValue: camera)
        _ppgProcessor = StateObject(wrappedValue: processor)
        _coordinator = StateObject(wrappedValue: flow)
        _cardioMonitor = StateObject(wrappedValue: CardioMonitorViewModel())
    }

    private var isActiveScan: Bool {
        if case .standby = coordinator.displayState { return false }
        return true
    }

    private var isFinishingOrComplete: Bool {
        switch coordinator.displayState {
        case .analyzing, .checkpoint, .completion, .report:
            return true
        default:
            return false
        }
    }

    /// Keeps LCD lit during active finger contact AND while finalizing/checkpoint/completing at 100%.
    private var isFingerEngaged: Bool {
        if isFinishingOrComplete { return true }
        return simulatedFinger ? isActiveScan : ppgProcessor.isFingerPresent
    }

    private var completedReport: VascularScanReport? {
        if case .report(let finalReport) = coordinator.displayState {
            return finalReport
        }
        return nil
    }

    private var isReportReady: Bool {
        completedReport != nil
    }

    private var isCameraPermissionDenied: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return cameraAuthStatus == .denied || cameraAuthStatus == .restricted
        #endif
    }

    private var displayedProgress: Double {
        switch coordinator.displayState {
        case .standby:
            return 0.0
        case .fingerContact:
            return 0.04
        case .vascularEmergence(_, _, let step, _):
            switch step {
            case .settle:  return 0.08
            case .breathe: return 0.12
            case .still:   return 0.15
            }
        case .measuring(_, _, let progress, _, _, _):
            return 0.15 + progress * 0.85
        case .analyzing, .checkpoint, .completion, .report:
            return 1.0
        }
    }

    private var displayedBPM: Double? {
        if simulatedFinger {
            switch coordinator.displayState {
            case .measuring, .analyzing, .checkpoint, .completion, .report:
                return mockBPM
            default:
                return nil
            }
        }
        return ppgProcessor.currentBPM
    }

    /// Compact inline LCD footer status hint only when actionable (otherwise defaults to `AI-EST.`).
    private var lcdStatusHint: String? {
        switch coordinator.displayState {
        case .measuring(_, _, _, let weak, let pressed, _):
            if pressed { return AppStrings.Scan.touchLighter }
            if weak { return AppStrings.Scan.holdStill }
            return nil
        case .checkpoint:
            return AppStrings.Scan.roundSaved
        case .analyzing:
            return AppStrings.Scan.analyzing
        case .completion, .report:
            return AppStrings.Scan.complete
        default:
            return nil
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            HeartBeatLensInstrumentView(
                cameraEngine: cameraEngine,
                metalDevice: metalDevice,
                renderBridge: renderBridge,
                thermalProfile: thermalGuard.profile,
                fingerPresent: isFingerEngaged,
                bpm: displayedBPM,
                signalQuality: simulatedFinger ? 0.86 : ppgProcessor.nsqi,
                ppg: cardioMonitor.ppg,
                ppgTimestamps: cardioMonitor.ppgTimestamps,
                ecg: cardioMonitor.ecg,
                abp: cardioMonitor.abp,
                inferenceStatus: cardioMonitor.inferenceMessage,
                scanProgress: displayedProgress,
                statusHint: lcdStatusHint
            )

            // Minimal hardware top bar: ONLY the top-right Power Off button
            HStack {
                Spacer()
                hardwarePowerButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .zIndex(10)

            // Camera permission fallback card (shown only if user previously denied camera access)
            if isCameraPermissionDenied {
                cameraPermissionOverlay
                    .zIndex(15)
            }

            #if DEBUG
            if showDebugPanel && !isReportReady {
                VStack {
                    phase5DebugDrawer
                        .padding(.top, 62)
                        .padding(.horizontal, 16)
                    Spacer()
                }
                .zIndex(20)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            #endif
        }
        // Directly observe coordinator's @Published displayState so `.report` is NEVER missed
        .onReceive(coordinator.$displayState) { state in
            guard !isCancelledByUser else { return }

            switch state {
            case .standby:
                // Clean reset if user lifted finger mid-scan before reaching analyzing
                if !didDispatchReportForCurrentRun {
                    refinementTask?.cancel()
                    refinementTask = nil
                    lastProgressMilestone = 0
                }

            case .measuring(_, _, let progress, let weak, let pressed, _):
                // Subtle milestone tick at 25% / 50% / 75% so seniors feel steady progress
                let bucket = Int((progress * 4.0).rounded(.down))
                if bucket > lastProgressMilestone && bucket >= 1 && bucket <= 3 {
                    lastProgressMilestone = bucket
                    HBLHardwareHaptics.detentTick()
                }
                // Debounced gentle warning haptic when finger presses too hard or shifts
                if (pressed || weak), Date().timeIntervalSince(lastGuidanceHapticDate) >= 2.6 {
                    lastGuidanceHapticDate = Date()
                    HBLHardwareHaptics.keyClick()
                }

            case .analyzing:
                startOptimalWindowRefinementIfNeeded()

            case .report(let finalReport):
                finalizeAndReturnHome(finalReport: finalReport)

            default:
                break
            }
        }
        .onChange(of: isFingerEngaged) { wasEngaged, nowEngaged in
            if !wasEngaged && nowEngaged {
                // Crisp hardware switch snap when LCD backlight wakes up on fingertip contact
                HBLHardwareHaptics.switchSnap()
            }
        }
        .onChange(of: isReportReady) { _, ready in
            if ready, !isCancelledByUser, let finalReport = completedReport {
                finalizeAndReturnHome(finalReport: finalReport)
            }
        }
        .onChange(of: thermalGuard.profile) { _, newProfile in
            applyThermalProfile(newProfile)
        }
        .onChange(of: ppgProcessor.isFingerPresent) { _, isPresent in
            // Do NOT clear live waveforms if the user lifts their finger right after hitting 100%
            if !isPresent && !isFinishingOrComplete {
                cardioMonitor.fingerRemoved()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                UIApplication.shared.isIdleTimerDisabled = false
                coordinator.stopSession()
                cardioMonitor.stop()
                cameraEngine.stop()
            case .active:
                cameraAuthStatus = AVCaptureDevice.authorizationStatus(for: .video)
                if !isReportReady && !simulatedFinger && !isCancelledByUser && !isCameraPermissionDenied {
                    UIApplication.shared.isIdleTimerDisabled = true
                    cameraEngine.start(torchEnabled: torchEnabled, targetFPS: cameraEngine.activeTargetFPS)
                    coordinator.startSession()
                }
            default:
                break
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            isCancelledByUser = false
            didDispatchReportForCurrentRun = false
            lastProgressMilestone = 0
            lastGuidanceHapticDate = .distantPast
            refinementTask?.cancel()
            refinementTask = nil
            finalizeTask?.cancel()
            finalizeTask = nil

            cameraAuthStatus = AVCaptureDevice.authorizationStatus(for: .video)

            let prof = profileStore.profile
            ppgProcessor.updateUserAge(prof.effectiveAge)
            cameraEngine.setTargetFPS(prof.cameraFPS)
            coordinator.scanScope = prof.scanRounds == 2 ? .dualRound : .singleRound
            coordinator.customDurationSeconds = prof.customDurationEnabled ? prof.customDurationSeconds : nil
            torchEnabled = prof.torchEnabled
            applyThermalProfile(thermalGuard.profile)
            ppgProcessor.cameraEngineForDiagnostics = cameraEngine
            ppgProcessor.onCardioReadingArmed = { [weak cardioMonitor = cardioMonitor] in
                cardioMonitor?.beginReading()
            }
            ppgProcessor.onCardioPPGSample = { [weak cardioMonitor = cardioMonitor, weak ppgProcessor = ppgProcessor] timestamp, sample, phase, quality, overPressed in
                cardioMonitor?.ingest(
                    timestamp: timestamp,
                    normalizedSample: sample,
                    phase: phase,
                    signalQuality: quality,
                    isOverPressed: overPressed,
                    referenceBPM: ppgProcessor?.currentBPM
                )
            }
            ppgProcessor.onCardioRawOpticalSample = { [weak cardioMonitor = cardioMonitor] timestamp, rawOptical, phase, quality, overPressed in
                cardioMonitor?.ingestRawOptical(
                    timestamp: timestamp,
                    rawOptical: rawOptical,
                    phase: phase,
                    signalQuality: quality,
                    isOverPressed: overPressed
                )
            }
            cameraEngine.bind(to: ppgProcessor)

            #if targetEnvironment(simulator)
            simulatedFinger = true
            coordinator.runSimulatedFullFlow(
                mockBPM: mockBPM,
                mockAge: mockVascularAge,
                tier: selectedTier
            )
            #else
            if !isCameraPermissionDenied {
                cameraEngine.start(torchEnabled: torchEnabled, targetFPS: cameraEngine.activeTargetFPS)
                coordinator.startSession()
            }
            #endif
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            refinementTask?.cancel()
            refinementTask = nil
            finalizeTask?.cancel()
            finalizeTask = nil
            coordinator.stopSession()
            cardioMonitor.stop()
            cameraEngine.stop()
        }
    }

    // MARK: - Top-Right Machined Hardware Power Off Button

    private var hardwarePowerButton: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [HBLHardwareTokens.bezelMid, HBLHardwareTokens.titaniumBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 44, height: 44)
                .overlay(
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.36), .white.opacity(0.08), .black.opacity(0.75)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.0
                        )
                )
                .shadow(color: .black.opacity(0.72), radius: 6, y: 3)

            Image(systemName: "power")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(HBLHardwareTokens.rubyTop)
        }
        .contentShape(Circle())
        .onTapGesture {
            HBLHardwareHaptics.keyClick()
            cancelScannerCleanly()
        }
        #if DEBUG
        .onLongPressGesture(minimumDuration: 0.55) {
            HBLHardwareHaptics.primaryPress()
            withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                showDebugPanel.toggle()
            }
        }
        #endif
        .accessibilityLabel(AppStrings.Scan.powerOffAccessibility)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Camera Permission Denied Hardware Overlay

    private var cameraPermissionOverlay: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()

            HBLTitaniumPanel(cornerRadius: 22, padding: 20, showScrews: true) {
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(HBLHardwareTokens.rubyTop)

                    Text(AppStrings.Scan.wideCameraGuideTitle)
                        .font(HBLHardwareFont.screenTitle(18))
                        .foregroundStyle(HBLHardwareTokens.inkPrimary)
                        .multilineTextAlignment(.center)

                    HBLHardwareActionButton(
                        title: AppStrings.Settings.title,
                        systemImage: "gearshape.fill",
                        style: .primaryTeal
                    ) {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
        }
    }

    // MARK: - Bulletproof Auto-Save & Auto-Return to Home When Progress Completes

    private func startOptimalWindowRefinementIfNeeded() {
        guard !isCancelledByUser, refinementTask == nil else { return }
        refinementTask = Task {
            await cardioMonitor.refineWithOptimalWindowIfNeeded(
                frames: ppgProcessor.latestRecordedCameraFrames,
                phase7B: ppgProcessor.latestPhase7BResult
            )
        }
    }

    private func finalizeAndReturnHome(finalReport: VascularScanReport) {
        guard !didDispatchReportForCurrentRun, !isCancelledByUser else { return }
        didDispatchReportForCurrentRun = true

        UIApplication.shared.isIdleTimerDisabled = false
        cameraEngine.stop()

        let pendingTask = refinementTask

        finalizeTask = Task { @MainActor in
            // True hard-capped wait (max 0.90s): unlike `withTaskGroup`, `awaitWithHardTimeout`
            // returns immediately at the deadline even if a synchronous CoreML call is still running.
            if let pendingTask {
                await awaitWithHardTimeout(pendingTask, timeoutNanoseconds: 900_000_000)
            }

            // If the user hit Power Off during the finalization window, abort cleanly without saving/printing.
            guard !Task.isCancelled, !isCancelledByUser else { return }

            cardioMonitor.stop(preservingLatestResult: true)

            let bundle = cardioMonitor.makeCompletedBundle(
                report: finalReport,
                phase7B: ppgProcessor.latestPhase7BResult
            )

            #if DEBUG
            HBLDebugLatestArchiveStore.shared.recordID = bundle.report.id
            HBLDebugLatestArchiveStore.shared.archiveURL = ppgProcessor.latestPhase7AArchiveURL
            HBLDebugLatestArchiveStore.shared.sha256 = ppgProcessor.latestPhase7ASHA256
            HBLDebugLatestArchiveStore.shared.phase7BResult = ppgProcessor.latestPhase7BResult
            #endif

            onScanCompleted?(bundle)

            let alignedPPG = bundle.canonicalPPG500.isEmpty ? bundle.livePPG : bundle.canonicalPPG500
            onReport?(
                finalReport,
                alignedPPG,
                bundle.aiECG500,
                bundle.aiABP500,
                bundle.abpMetrics
            )

            HBLHardwareHaptics.confirmSuccess()

            // Brief beat before sliding back to Home to print thermal receipt
            try? await Task.sleep(nanoseconds: 100_000_000)
            guard !Task.isCancelled, !isCancelledByUser else { return }

            coordinator.stopSession()
            onExit?()
            dismiss()
        }
    }

    /// Race an unstructured task against a true hard timeout without blocking on non-cancellable `Task.value`.
    @MainActor
    private func awaitWithHardTimeout(_ task: Task<Void, Never>, timeoutNanoseconds: UInt64) async {
        var didResume = false
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let waiter = Task { @MainActor in
                await task.value
                if !didResume {
                    didResume = true
                    continuation.resume()
                }
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: timeoutNanoseconds)
                if !didResume {
                    didResume = true
                    task.cancel()
                    waiter.cancel()
                    continuation.resume()
                }
            }
        }
    }

    /// Invoked strictly by the top-right Power Off button. Cancels everything and suppresses paper print.
    private func cancelScannerCleanly() {
        isCancelledByUser = true
        UIApplication.shared.isIdleTimerDisabled = false
        refinementTask?.cancel()
        refinementTask = nil
        finalizeTask?.cancel()
        finalizeTask = nil
        coordinator.stopSession()
        cardioMonitor.stop()
        cameraEngine.stop()
        if let onCancel {
            onCancel()
        } else {
            onExit?()
        }
        dismiss()
    }

    private func applyThermalProfile(_ profile: ThermalRenderProfile) {
        renderBridge.update {
            $0.activeRBCInstanceCount = profile.rbcInstanceCount
        }
    }

    #if DEBUG
    private var phase5DebugDrawer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Phase 7B · Dual-Track IBI + VPG/APG")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Toggle("Sim Flow", isOn: $simulatedFinger)
                    .labelsHidden()
                    .tint(.red)
                    .onChange(of: simulatedFinger) { _, newVal in
                        if newVal {
                            coordinator.runSimulatedFullFlow(
                                mockBPM: mockBPM,
                                mockAge: mockVascularAge,
                                tier: selectedTier
                            )
                        } else {
                            coordinator.stopSimulatedFlow()
                        }
                    }
                Text("Sim")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.75))
            }

            HStack(spacing: 8) {
                Text("Capture FPS")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.75))
                Picker("Capture FPS", selection: Binding(
                    get: { cameraEngine.activeTargetFPS },
                    set: { cameraEngine.setTargetFPS($0) }
                )) {
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
                .pickerStyle(.segmented)
            }

            let liveCam = cameraEngine.diagnosticsRecorder.currentLiveStats()
            HStack(spacing: 8) {
                Text(String(format: "Act %.1f fps · Jit %.1fms", liveCam.actualFPS, liveCam.jitterMs))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.cyan)
                Spacer()
                Text(String(format: "ISO %.0f · %.1fms", liveCam.currentISO, liveCam.currentExposureMs))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.82))
            }

            Picker("Scope", selection: Binding(
                get: { coordinator.scanScope },
                set: { newScope in
                    coordinator.switchScope(to: newScope)
                    if simulatedFinger {
                        coordinator.runSimulatedFullFlow(
                            mockBPM: mockBPM,
                            mockAge: mockVascularAge,
                            tier: selectedTier
                        )
                    }
                }
            )) {
                ForEach(ScanFlowScope.allCases) { scope in
                    Text(scope.title).tag(scope)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 10) {
                Label(ppgProcessor.isCoreMLReady ? "ML Ready" : "ML Missing",
                      systemImage: ppgProcessor.isCoreMLReady ? "cpu.fill" : "exclamationmark.triangle")
                    .font(.caption2)
                    .foregroundStyle(ppgProcessor.isCoreMLReady ? .green : .red)

                Label(ppgProcessor.isHardwareLocked ? "AE Locked" : "Adaptive",
                      systemImage: ppgProcessor.isHardwareLocked ? "lock.fill" : "lock.open")
                    .font(.caption2)
                    .foregroundStyle(ppgProcessor.isHardwareLocked ? .green : .orange)

                Text(String(format: "NSQI %.2f", ppgProcessor.nsqi))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
            }

            HStack {
                Toggle("Fast 8s Round", isOn: Binding(
                    get: { coordinator.fastTestMode },
                    set: { coordinator.toggleFastTestMode($0) }
                ))
                .font(.caption)
                .tint(.cyan)
            }

            Toggle(cameraEngine.isTorchOn ? "Rear Flash Torch (ON)" : "Rear Flash Torch (OFF)", isOn: $torchEnabled)
                .font(.caption)
                .tint(.orange)
                .onChange(of: torchEnabled) { _, on in
                    cameraEngine.setTorch(enabled: on)
                }

            Button("Close Debug Panel") {
                withAnimation(.easeOut(duration: 0.2)) { showDebugPanel = false }
            }
            .font(.caption.bold())
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.white.opacity(0.14), lineWidth: 0.8)
        )
    }
    #endif
}
