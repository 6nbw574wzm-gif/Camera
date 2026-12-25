import Foundation
import UIKit
import Combine

/// Phase 4 全流程协调器（对齐原工程 DisplayEngine + MeasurementFlowCoordinator）
/// 核心职责：
/// 1. 编排四阶段无缝状态机：Standby -> Finger Contact -> Vascular Emergence (03->02->01) -> Measuring -> Analyzing -> Checkpoint -> Completion -> Report
/// 2. 管理单轮（15s）与双轮（R1 20s + R2 30s）全流程，跨轮缓存 R1 收敛的视觉档位与血管年龄
/// 3. 严格执行触觉双锚点：仅在「脉搏锁定切入录制瞬间」与「全部完成瞬间」各触发一次触觉反馈
@MainActor
final class ScanFlowCoordinator: ObservableObject {

    // MARK: - Published State

    @Published private(set) var displayState: ScanFlowDisplayState = .standby(reading: 1, totalReadings: 1)
    @Published var scanScope: ScanFlowScope = .singleRound
    @Published var fastTestMode: Bool = false
    /// Optional per-round duration override configured from Settings. Nil preserves the original 15s / 20s+30s cadence.
    @Published var customDurationSeconds: Double? = nil
    @Published private(set) var completedReadings: [VascularReadingSnapshot] = []
    @Published private(set) var currentReadingIndex: Int = 1

    // MARK: - Dependencies

    let processor: RealtimePPGProcessor
    let renderBridge: VascularRenderStateBridge

    // MARK: - Haptic Dual Anchors (严格仅首尾两点震动)

    private let lockAnchorHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let completionAnchorHaptic = UINotificationFeedbackGenerator()

    // MARK: - Orchestration State

    private var settlingTask: Task<Void, Never>?
    private var transitionTask: Task<Void, Never>?
    private var simDemoTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    /// 双轮跨轮视觉缓存（R1 收敛后保存，供 R2 无缝衔接，杜绝风格跳变）
    private var cachedCrossRoundMapping: VascularParameterMapper.VisualMapping? = nil
    private var cachedCrossRoundAge: Double? = nil

    private var isSettlingCompleted = false
    private var isCurrentReadingPPGLocked = false

    // MARK: - Timing (与 DisplayEngine.swift 对齐)

    private enum Timing {
        static let settleStepNs: UInt64 = 1_200_000_000      // 每拍 1.2s (03->02->01 共 3.6s，完美对齐 3.5s rPPG 锁定)
        static let shortAnalysisNs: UInt64 = 300_000_000     // R1 分析 0.30s
        static let finalAnalysisNs: UInt64 = 250_000_000     // 最终轮分析 0.25s（若需最优窗精修由 VascularScanView 限幅等待）
        static let checkpointHoldNs: UInt64 = 1_100_000_000  // R1->R2 中继保持 1.1s
        static let completionHoldNs: UInt64 = 450_000_000    // 完成仪式 0.45s（清晰展示 100% SCAN COMPLETE 后干脆退回首页）
    }

    init(processor: RealtimePPGProcessor, renderBridge: VascularRenderStateBridge) {
        self.processor = processor
        self.renderBridge = renderBridge
        bindProcessor()
    }

    // MARK: - Public Lifecycle

    func startSession() {
        cancelAllTasks()
        completedReadings.removeAll()
        cachedCrossRoundMapping = nil
        cachedCrossRoundAge = nil
        currentReadingIndex = 1

        lockAnchorHaptic.prepare()
        completionAnchorHaptic.prepare()

        // 彻底清零上一轮残留状态（强制 isFingerPresent = false），防止点击 Scan Again 时
        // 在相机重启与自动曝光未稳前抢跑进入预热倒计时
        processor.resetAllSessions(unlockHardware: true)
        armCurrentReading(unlockHardware: true)
    }

    func switchScope(to newScope: ScanFlowScope) {
        guard scanScope != newScope else { return }
        scanScope = newScope
        startSession()
    }

    func toggleFastTestMode(_ enabled: Bool) {
        fastTestMode = enabled
        if case .standby = displayState {
            armCurrentReading(unlockHardware: false)
        }
    }

    func stopSession() {
        cancelAllTasks()
        processor.resetAllSessions(unlockHardware: true)
    }

    /// 供模拟器或无真机环境演练完整四阶段闭环（接触 -> 03/02/01 -> 实测 -> CoreML 演化 -> 报告）
    func runSimulatedFullFlow(mockBPM: Double, mockAge: Double, tier: VascularVisualTier) {
        cancelAllTasks()
        completedReadings.removeAll()
        currentReadingIndex = 1

        let total = scanScope.targetReadingCount
        let mapper = processor.parameterMapper
        let userAge = processor.userChronologicalAge

        simDemoTask = Task { @MainActor [weak self] in
            guard let self else { return }
            self.renderBridge.update {
                $0.useSimulatedFinger = true
                $0.useLivePPGDrive = false
                $0.fingerPresence = 1.0
                $0.bpm = Float(mockBPM)
                $0.signalConfidence = 1.0
            }

            for reading in 1...total {
                self.currentReadingIndex = reading

                // Stage 1: Contact
                self.displayState = .fingerContact(reading: reading, totalReadings: total)
                self.renderBridge.update { $0.targetEmergence = 0.22 }
                try? await Task.sleep(nanoseconds: 650_000_000)
                if Task.isCancelled { return }

                // Stage 2: Settling 03 -> 02 -> 01
                for step in [SettlingStep.settle, .breathe, .still] {
                    self.displayState = .vascularEmergence(reading: reading, totalReadings: total, step: step, awaitingLock: false)
                    let targetEm: Float = step == .settle ? 0.48 : (step == .breathe ? 0.74 : 0.96)
                    self.renderBridge.update { $0.targetEmergence = targetEm }
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    if Task.isCancelled { return }
                }

                // Stage 3 -> 4: Measuring + Lock Anchor #1
                self.lockAnchorHaptic.impactOccurred(intensity: 0.75)
                self.renderBridge.update { $0.targetEmergence = 1.0 }

                let steps = 40
                for s in 1...steps {
                    let prog = Double(s) / Double(steps)
                    let personalized = (reading > 1) || (prog >= 0.45)
                    if personalized {
                        self.renderBridge.update {
                            $0.visualTier = tier.normalizedTier
                            $0.wallRoughness = tier.wallRoughness
                            $0.bulgeAmplitude = tier.bulgeAmplitude
                            $0.vesselCurvature = tier.curvature
                        }
                    }
                    self.displayState = .measuring(
                        reading: reading,
                        totalReadings: total,
                        progress: prog,
                        isWeakSignal: false,
                        isOverPressed: false,
                        isPersonalized: personalized
                    )
                    try? await Task.sleep(nanoseconds: 140_000_000)
                    if Task.isCancelled { return }
                }

                let mapping = mapper.map(vascularAge: mockAge, chronologicalAge: userAge, isConverged: true)
                let snap = VascularReadingSnapshot(
                    id: UUID(),
                    readingIndex: reading,
                    timestamp: Date(),
                    bpm: mockBPM,
                    hrv: 48.0,
                    vascularAge: mockAge,
                    isVascularAgeConverged: true,
                    visualMapping: mapping,
                    nsqi: 0.84,
                    snr: 8.6,
                    flowLabel: "Steady"
                )
                self.completedReadings.append(snap)

                // Analyzing
                self.displayState = .analyzing(reading: reading, totalReadings: total)
                try? await Task.sleep(nanoseconds: reading < total ? Timing.shortAnalysisNs : Timing.finalAnalysisNs)
                if Task.isCancelled { return }

                if reading < total {
                    self.displayState = .checkpoint(completedReading: reading, totalReadings: total)
                    try? await Task.sleep(nanoseconds: Timing.checkpointHoldNs)
                    if Task.isCancelled { return }
                }
            }

            // Completion + Anchor #2
            self.displayState = .completion
            self.completionAnchorHaptic.notificationOccurred(.success)
            try? await Task.sleep(nanoseconds: Timing.completionHoldNs)
            if Task.isCancelled { return }

            let report = VascularScanReport.aggregate(
                scope: self.scanScope,
                readings: self.completedReadings,
                userAge: userAge,
                mapper: mapper
            )
            self.displayState = .report(report)
        }
    }

    func stopSimulatedFlow() {
        simDemoTask?.cancel()
        simDemoTask = nil
        renderBridge.update {
            $0.useSimulatedFinger = false
            $0.fingerPresence = 0.0
            $0.targetEmergence = 0.0
        }
        startSession()
    }

    // MARK: - Processor Binding

    private func bindProcessor() {
        processor.onFingerDetected = { [weak self] in
            self?.handleFingerDetected()
        }

        processor.onFingerRemoved = { [weak self] in
            self?.handleFingerRemoved()
        }

        processor.onPPGLocked = { [weak self] in
            self?.handlePPGLocked()
        }

        processor.onReadingCompleted = { [weak self] snapshot in
            self?.handleReadingCompleted(snapshot)
        }

        // 实时同步录制进度、弱信号、防重按 MQI 与 CoreML 个体化收敛状态
        Publishers.CombineLatest4(
            processor.$recordingProgress,
            processor.$pipelinePhase,
            processor.$isFingerOverPressed,
            processor.$isVascularAgeConverged
        )
        .sink { [weak self] progress, pipePhase, isOverPressed, isConverged in
            guard let self else { return }
            if case .measuring(let reading, let total, _, _, _, _) = self.displayState {
                let isWeak = (pipePhase == .weakSignal)
                let personalized = isConverged || (self.cachedCrossRoundMapping != nil)
                self.displayState = .measuring(
                    reading: reading,
                    totalReadings: total,
                    progress: progress,
                    isWeakSignal: isWeak,
                    isOverPressed: isOverPressed,
                    isPersonalized: personalized
                )
            }
        }
        .store(in: &cancellables)
    }

    // MARK: - Reading Lifecycle Orchestration

    private func armCurrentReading(unlockHardware: Bool) {
        settlingTask?.cancel()
        settlingTask = nil
        isSettlingCompleted = false
        isCurrentReadingPPGLocked = false

        let total = scanScope.targetReadingCount
        let duration = customDurationSeconds ?? scanScope.recordingDuration(forReading: currentReadingIndex, fastTestMode: fastTestMode)
        displayState = .standby(reading: currentReadingIndex, totalReadings: total)

        processor.armForReading(
            readingIndex: currentReadingIndex,
            duration: duration,
            cachedMapping: cachedCrossRoundMapping,
            cachedAge: cachedCrossRoundAge,
            unlockHardware: unlockHardware
        )
    }

    private func handleFingerDetected() {
        guard !renderBridge.read().useSimulatedFinger else { return }
        let total = scanScope.targetReadingCount
        let reading = currentReadingIndex

        isSettlingCompleted = false
        isCurrentReadingPPGLocked = false
        displayState = .fingerContact(reading: reading, totalReadings: total)

        // 并行启动：0.65s 接触预热 -> 03 -> 02 -> 01 完整三拍沉静倒计时
        settlingTask?.cancel()
        settlingTask = Task { @MainActor [weak self] in
            guard let self else { return }

            // 等待 Stage 1 接触预热（0.65s）
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard !Task.isCancelled, self.processor.isFingerPresent else { return }

            // Stage 2: 保证 03 -> 02 -> 01 三拍完整展示（不提前跳拍）
            for step in [SettlingStep.settle, .breathe, .still] {
                self.displayState = .vascularEmergence(
                    reading: reading,
                    totalReadings: total,
                    step: step,
                    awaitingLock: false
                )
                try? await Task.sleep(nanoseconds: Timing.settleStepNs)
                guard !Task.isCancelled, self.processor.isFingerPresent else { return }
            }

            self.isSettlingCompleted = true

            if self.isCurrentReadingPPGLocked {
                self.enterMeasuringStage()
            } else {
                // 若 01 播完后 rPPG 尚未锁定，停留在 01 柔和等待锁定
                self.displayState = .vascularEmergence(
                    reading: reading,
                    totalReadings: total,
                    step: .still,
                    awaitingLock: true
                )
            }
        }
    }

    private func handlePPGLocked() {
        isCurrentReadingPPGLocked = true
        if isSettlingCompleted {
            enterMeasuringStage()
        }
    }

    private func enterMeasuringStage() {
        let reading = currentReadingIndex
        let total = scanScope.targetReadingCount
        let alreadyPersonalized = processor.isVascularAgeConverged || (cachedCrossRoundMapping != nil)

        displayState = .measuring(
            reading: reading,
            totalReadings: total,
            progress: 0.0,
            isWeakSignal: false,
            isOverPressed: false,
            isPersonalized: alreadyPersonalized
        )

        processor.beginRecordingPhase()

        // 触觉双锚点 #1：脉搏锁死正式切入录制瞬间触发一次中度确认震动
        lockAnchorHaptic.impactOccurred(intensity: 0.75)
    }

    private func handleFingerRemoved() {
        settlingTask?.cancel()
        settlingTask = nil
        isSettlingCompleted = false
        isCurrentReadingPPGLocked = false

        // 仅回退当前未完成轮次；双轮模式下若 R1 已完成，则保留 R1 成果等待放回续测 R2
        switch displayState {
        case .fingerContact, .vascularEmergence, .measuring:
            let total = scanScope.targetReadingCount
            displayState = .standby(reading: currentReadingIndex, totalReadings: total)
        default:
            break
        }
    }

    private func handleReadingCompleted(_ snapshot: VascularReadingSnapshot) {
        settlingTask?.cancel()
        settlingTask = nil

        completedReadings.append(snapshot)

        // 严格仅缓存真正达到收敛条件的视觉档位，绝不绕过收敛门控
        if snapshot.isVascularAgeConverged, let convergedAge = snapshot.vascularAge {
            cachedCrossRoundMapping = snapshot.visualMapping
            cachedCrossRoundAge = convergedAge
        }

        let reading = currentReadingIndex
        let total = scanScope.targetReadingCount

        transitionTask?.cancel()
        transitionTask = Task { @MainActor [weak self] in
            guard let self else { return }

            // 1. 短分析过渡
            self.displayState = .analyzing(reading: reading, totalReadings: total)
            let analysisWait = (reading >= total) ? Timing.finalAnalysisNs : Timing.shortAnalysisNs
            try? await Task.sleep(nanoseconds: analysisWait)
            guard !Task.isCancelled else { return }

            if reading < total {
                // 2A. 双轮中继 Checkpoint -> 自动衔接下一轮（R2）
                self.displayState = .checkpoint(completedReading: reading, totalReadings: total)
                try? await Task.sleep(nanoseconds: Timing.checkpointHoldNs)
                guard !Task.isCancelled else { return }

                self.currentReadingIndex = reading + 1
                self.armCurrentReading(unlockHardware: true)
            } else {
                // 2B. 最终轮完成仪式 + 触觉双锚点 #2（.success）
                self.displayState = .completion
                self.completionAnchorHaptic.notificationOccurred(.success)
                self.processor.pauseAcquisitionForTransition(keepVesselVisible: true)
                try? await Task.sleep(nanoseconds: Timing.completionHoldNs)
                guard !Task.isCancelled else { return }

                let report = VascularScanReport.aggregate(
                    scope: self.scanScope,
                    readings: self.completedReadings,
                    userAge: self.processor.userChronologicalAge,
                    mapper: self.processor.parameterMapper
                )
                self.displayState = .report(report)
            }
        }
    }

    private func cancelAllTasks() {
        settlingTask?.cancel()
        settlingTask = nil
        transitionTask?.cancel()
        transitionTask = nil
        simDemoTask?.cancel()
        simDemoTask = nil
    }
}
