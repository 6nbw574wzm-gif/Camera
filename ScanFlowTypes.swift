import Foundation

/// 扫描模式：单轮快速扫描 vs 双轮深度校验
enum ScanFlowScope: String, CaseIterable, Identifiable, Sendable {
    case singleRound   // 单轮心率与脉搏扫描（15s）
    case dualRound     // 双轮深度校验扫描（R1: 20s + R2: 30s，跨轮视觉衔接 + 结果聚合）

    var id: String { rawValue }

    var title: String {
        switch self {
        case .singleRound: return AppStrings.Settings.oneRound
        case .dualRound:   return AppStrings.Settings.twoRounds
        }
    }

    var targetReadingCount: Int {
        switch self {
        case .singleRound: return 1
        case .dualRound:   return 2
        }
    }

    func recordingDuration(forReading reading: Int, fastTestMode: Bool) -> TimeInterval {
        if fastTestMode { return 8.0 }
        switch self {
        case .singleRound:
            return 15.0
        case .dualRound:
            return reading >= 2 ? 30.0 : 20.0
        }
    }
}

/// 3 拍沉静倒计时阶段（03 -> 02 -> 01，统一指尖采集文案）
enum SettlingStep: Int, Equatable, Sendable {
    case settle  = 3   // 03 · 轻放指尖
    case breathe = 2   // 02 · 自然呼吸
    case still   = 1   // 01 · 保持静止

    var countdownBadge: String {
        String(format: "%02d", rawValue)
    }

    var instructionText: String {
        switch self {
        case .settle:  return AppStrings.Scan.settlingSettle
        case .breathe: return AppStrings.Scan.settlingBreathe
        case .still:   return AppStrings.Scan.settlingStill
        }
    }
}

/// 四阶段可视化与全流程显示状态机
enum ScanFlowDisplayState: Equatable, Sendable {
    case standby(reading: Int, totalReadings: Int)
    case fingerContact(reading: Int, totalReadings: Int)
    case vascularEmergence(reading: Int, totalReadings: Int, step: SettlingStep, awaitingLock: Bool)
    case measuring(reading: Int, totalReadings: Int, progress: Double, isWeakSignal: Bool, isOverPressed: Bool, isPersonalized: Bool)
    case analyzing(reading: Int, totalReadings: Int)
    case checkpoint(completedReading: Int, totalReadings: Int)
    case completion
    case report(VascularScanReport)
}

/// 极简三端一致性校验导出数据结构（每次测量完成一键导出 JSON）
struct ScanDiagnosticExport: Codable, Equatable, Sendable {
    let timestampISO8601: String
    let readingIndex: Int
    let measurementDurationSeconds: Double
    let samplingRateHz: Double
    let bpm: Double
    let hrv: Double?
    let nsqi: Double
    let snr: Double
    let userChronologicalAge: Int
    let selectedChannel: String             // "green" | "red"
    let beatsUsed: Int
    let input100: [Float]                   // 实际送入 CoreML 的 100 点 Float
    let rawModelOutput: Double?             // CoreML 未钳位原始输出
    let clampedAge: Double?                 // 限幅 [18, 95] 后的单次年龄
    let medianVascularAge: Double?          // 滚动中位数年龄
    let sampleCount: Int
    let recentSpread: Double
    let morphologyQuality: Double?          // Phase 5.2 独立形态质量分 MQI (0..1)
    let peakIndex: Int?                     // 收缩主峰索引 (0..99)
    let top80Width: Int?                    // 峰顶 80% 平台宽度（防重按指标）
    let overPressedSkippedWindows: Int      // 因按压过重被 MQI 拦截的窗口数
    let isConverged: Bool                   // 模型真实收敛标志（未经绕过）
    let predictionsHistory: [Double]
    let rawGreen: [Double]                  // 本轮完整原始绿通道光强序列
    let rawRed: [Double]                    // 本轮完整原始红通道光强序列

    enum CodingKeys: String, CodingKey {
        case timestampISO8601 = "timestamp_iso8601"
        case readingIndex = "reading_index"
        case measurementDurationSeconds = "measurement_duration_seconds"
        case samplingRateHz = "sampling_rate_hz"
        case bpm
        case hrv
        case nsqi
        case snr
        case userChronologicalAge = "user_chronological_age"
        case selectedChannel = "selected_channel"
        case beatsUsed = "beats_used"
        case input100 = "input_100"
        case rawModelOutput = "raw_model_output"
        case clampedAge = "clamped_age"
        case medianVascularAge = "median_vascular_age"
        case sampleCount = "sample_count"
        case recentSpread = "recent_spread"
        case morphologyQuality = "morphology_quality"
        case peakIndex = "peak_index"
        case top80Width = "top80_width"
        case overPressedSkippedWindows = "over_pressed_skipped_windows"
        case isConverged = "is_converged"
        case predictionsHistory = "predictions_history"
        case rawGreen = "raw_green"
        case rawRed = "raw_red"
    }
}

/// 单轮有效测量快照
struct VascularReadingSnapshot: Equatable, Sendable, Identifiable {
    let id: UUID
    let readingIndex: Int
    let timestamp: Date
    let bpm: Double
    let hrv: Double?
    let vascularAge: Double?
    let isVascularAgeConverged: Bool
    let visualMapping: VascularParameterMapper.VisualMapping
    let nsqi: Double
    let snr: Double
    let flowLabel: String
    let diagnosticExport: ScanDiagnosticExport?

    init(
        id: UUID,
        readingIndex: Int,
        timestamp: Date,
        bpm: Double,
        hrv: Double?,
        vascularAge: Double?,
        isVascularAgeConverged: Bool,
        visualMapping: VascularParameterMapper.VisualMapping,
        nsqi: Double,
        snr: Double,
        flowLabel: String,
        diagnosticExport: ScanDiagnosticExport? = nil
    ) {
        self.id = id
        self.readingIndex = readingIndex
        self.timestamp = timestamp
        self.bpm = bpm
        self.hrv = hrv
        self.vascularAge = vascularAge
        self.isVascularAgeConverged = isVascularAgeConverged
        self.visualMapping = visualMapping
        self.nsqi = nsqi
        self.snr = snr
        self.flowLabel = flowLabel
        self.diagnosticExport = diagnosticExport
    }
}

/// 最终聚合报告（单轮直出 / 双轮自动聚合 R1 + R2 均值；严格遵守模型收敛门控）
struct VascularScanReport: Equatable, Sendable, Identifiable {
    let id: UUID
    let timestamp: Date
    let scope: ScanFlowScope
    let readings: [VascularReadingSnapshot]
    let aggregatedBPM: Double
    let aggregatedHRV: Double?
    let aggregatedVascularAge: Double?
    let isVascularAgeConverged: Bool
    let userChronologicalAge: Int
    let finalVisualTier: VascularVisualTier
    let ageGap: Double?
    let averageSignalQuality: Double
    let flowSummary: String
    let latestDiagnosticExport: ScanDiagnosticExport?

    var signalConfidenceLabel: String {
        AppStrings.Confidence.localized(forQuality: averageSignalQuality)
    }

    static func aggregate(
        scope: ScanFlowScope,
        readings: [VascularReadingSnapshot],
        userAge: Int,
        mapper: VascularParameterMapper
    ) -> VascularScanReport {
        let validBPMs = readings.map(\.bpm).filter { $0 > 0 }
        let avgBPM = validBPMs.isEmpty ? 72.0 : validBPMs.reduce(0, +) / Double(validBPMs.count)

        let validHRVs = readings.compactMap(\.hrv).filter { $0 > 0 }
        let avgHRV: Double? = validHRVs.isEmpty ? nil : validHRVs.reduce(0, +) / Double(validHRVs.count)

        // 严格只采纳真正达到收敛条件的读数，绝不绕过收敛门控
        let convergedAges = readings
            .filter(\.isVascularAgeConverged)
            .compactMap(\.vascularAge)
            .filter { $0.isFinite && $0 >= 18 }
        let hasConverged = !convergedAges.isEmpty
        let avgAge: Double? = hasConverged
            ? convergedAges.reduce(0, +) / Double(convergedAges.count)
            : nil

        let avgSQI = readings.isEmpty
            ? 0.75
            : readings.map(\.nsqi).reduce(0, +) / Double(readings.count)

        let mapping = mapper.map(
            vascularAge: avgAge,
            chronologicalAge: userAge,
            isConverged: hasConverged
        )

        let flowSummary = readings.last?.flowLabel ?? AppStrings.Home.rhythmSteady
        let latestExport = readings.reversed().compactMap(\.diagnosticExport).first

        return VascularScanReport(
            id: UUID(),
            timestamp: Date(),
            scope: scope,
            readings: readings,
            aggregatedBPM: avgBPM,
            aggregatedHRV: avgHRV,
            aggregatedVascularAge: avgAge,
            isVascularAgeConverged: hasConverged,
            userChronologicalAge: userAge,
            finalVisualTier: mapping.tier,
            ageGap: mapping.ageGap,
            averageSignalQuality: avgSQI,
            flowSummary: flowSummary,
            latestDiagnosticExport: latestExport
        )
    }
}
