import Foundation
import CoreML

/// Phase 5.3.1 端侧 PPGVascularAge_FP32 滚动推理与独立 MQI/MAD 收敛门控器
/// - 强制使用 CPU_ONLY，与 Metal 血管渲染管线零 GPU 抢占
/// - 独立拦截「重按压扁」与「弱振幅量化底噪」窗口，防止热舒张尾段或误按污染收敛
/// - 采用最近 5 窗鲁棒 MAD 收敛判据，防止单窗偶发跳变误杀整轮稳态收敛
final class VascularAgeEstimator: @unchecked Sendable {

    struct EstimateUpdate: Sendable {
        let rawModelOutput: Double       // 未钳位的 CoreML 原始标量输出
        let clampedAge: Double           // 限幅至 [18, 95] 后的单次年龄
        let medianVascularAge: Double    // MAD 过滤后的鲁棒中位数年龄
        let sampleCount: Int
        let recentSpread: Double
        let recentMAD: Double
        let isConverged: Bool
        let beatsUsed: Int
        let input100: [Float]            // 实际写入 MLMultiArray 的 100 点 Float
        let predictionsHistory: [Double]
        let quality: PPGMorphologyPreprocessor.MorphologyQuality
    }

    enum InferenceOutcome: Sendable {
        /// 本窗口通过 MQI 形态与幅值门控并完成推理
        case predicted(EstimateUpdate)
        /// 检测到按压过重压扁收缩峰，跳过本次 CoreML 推理（心率不受影响），引导用户轻触
        case skippedOverPressed(PPGMorphologyPreprocessor.MorphologyQuality)
        /// 本窗口幅值衰减（量化底噪）或形态不足，静默跳过（不误报 Too Heavy）
        case skippedInsufficientSignal
    }

    private let preprocessor = PPGMorphologyPreprocessor(samplingRate: 30.0)
    private var model: MLModel?
    private let modelLock = NSLock()

    private var predictions: [Double] = []
    private var latestUpdate: EstimateUpdate?
    private let minSamplesForConvergence = 4
    private let maxRobustSigmaForConvergence = 4.5  // 1.4826 * MAD <= 4.5 岁即判定鲁棒收敛
    private let maxRecentSigmaGuard = 5.5           // 近期 5 窗防剧烈漂移保护上限

    private(set) var modelLoadError: String?

    init() {
        loadModelIfNeeded()
    }

    var isModelLoaded: Bool {
        modelLock.lock()
        defer { modelLock.unlock() }
        return model != nil
    }

    var lastEstimateUpdate: EstimateUpdate? {
        modelLock.lock()
        defer { modelLock.unlock() }
        return latestUpdate
    }

    func reset() {
        modelLock.lock()
        predictions.removeAll(keepingCapacity: true)
        latestUpdate = nil
        modelLock.unlock()
    }

    private func loadModelIfNeeded() {
        modelLock.lock()
        defer { modelLock.unlock() }
        guard model == nil else { return }

        let config = MLModelConfiguration()
        config.computeUnits = .cpuOnly

        let bundle = Bundle.main
        if let compiledURL = bundle.url(forResource: "PPGVascularAge_FP32", withExtension: "mlmodelc") {
            do {
                model = try MLModel(contentsOf: compiledURL, configuration: config)
                modelLoadError = nil
                return
            } catch {
                modelLoadError = error.localizedDescription
            }
        }

        if let packageURL = bundle.url(forResource: "PPGVascularAge_FP32", withExtension: "mlpackage") {
            do {
                let compiled = try MLModel.compileModel(at: packageURL)
                model = try MLModel(contentsOf: compiled, configuration: config)
                modelLoadError = nil
                return
            } catch {
                modelLoadError = error.localizedDescription
            }
        }

        if model == nil && modelLoadError == nil {
            modelLoadError = "PPGVascularAge_FP32.mlpackage not found in app bundle."
        }
    }

    /// 在后台线程执行单次滚动推理（独立 MQI + 防重按 + 防弱振幅量化底噪）
    func runRollingInference(
        rawOpticalWindow: [Double],
        referenceBPM: Double?,
        nsqi: Double
    ) -> InferenceOutcome {
        guard nsqi >= 0.30 else { return .skippedInsufficientSignal }

        loadModelIfNeeded()
        modelLock.lock()
        let activeModel = self.model
        modelLock.unlock()
        guard let activeModel else { return .skippedInsufficientSignal }

        guard let template = preprocessor.buildNormalizedTemplate(
            rawOpticalWindow: rawOpticalWindow,
            referenceBPM: referenceBPM
        ) else {
            return .skippedInsufficientSignal
        }

        // 1. 独立防重按门控：重按压扁收缩峰时坚决不喂脏波形给 CoreML
        if template.quality.isOverPressed {
            return .skippedOverPressed(template.quality)
        }

        // 2. 弱振幅量化底噪门控：热舒张或灌注偏低导致交流幅值跌近底噪时静默跳过，不污染收敛
        if template.quality.isWeakAmplitude {
            return .skippedInsufficientSignal
        }

        // 3. 形态综合质量门控
        guard template.quality.mqiScore >= 0.50 else {
            return .skippedInsufficientSignal
        }

        let input100 = template.normalizedTemplate
        guard input100.count == 100 else { return .skippedInsufficientSignal }

        guard let inputArray = try? MLMultiArray(shape: [1, 1, 100], dataType: .float32) else {
            return .skippedInsufficientSignal
        }
        let strideLast = inputArray.strides.count >= 3 ? inputArray.strides[2].intValue : 1
        let ptr = inputArray.dataPointer.assumingMemoryBound(to: Float32.self)
        for i in 0..<100 {
            ptr[i * strideLast] = input100[i]
        }

        guard let provider = try? MLDictionaryFeatureProvider(dictionary: [
            "ppg": MLFeatureValue(multiArray: inputArray)
        ]),
              let output = try? activeModel.prediction(from: provider),
              let ageArray = output.featureValue(for: "vascular_age")?.multiArrayValue,
              ageArray.count > 0 else {
            return .skippedInsufficientSignal
        }

        let rawAge = Double(truncating: ageArray[0])
        guard rawAge.isFinite else { return .skippedInsufficientSignal }

        let clampedAge = min(95.0, max(18.0, rawAge))

        modelLock.lock()
        predictions.append(clampedAge)
        if predictions.count > 12 {
            predictions.removeFirst()
        }
        let history = predictions
        modelLock.unlock()

        // 4. MAD 异常值剔除 + 鲁棒中位数融合
        let baseMed = median(history)
        let overallMAD = median(history.map { abs($0 - baseMed) })
        let overallSigma = 1.4826 * overallMAD
        let madLimit = max(5.0, 2.5 * overallSigma)
        let filteredHistory = history.filter { abs($0 - baseMed) <= madLimit }
        let robustMedian = median(filteredHistory.isEmpty ? history : filteredHistory)

        // 5. 鲁棒 MAD 收敛判据（替代易被单窗跳变一票否决的近 3 窗原始极差）
        let recent5 = Array(history.suffix(5))
        let recent5Med = median(recent5)
        let recent5MAD = median(recent5.map { abs($0 - recent5Med) })
        let recent5Sigma = 1.4826 * recent5MAD

        let recent3 = Array(history.suffix(3))
        let spread3 = (recent3.max() ?? robustMedian) - (recent3.min() ?? robustMedian)

        let converged = history.count >= minSamplesForConvergence
            && recent5Sigma <= maxRecentSigmaGuard
            && (recent5Sigma <= maxRobustSigmaForConvergence || overallSigma <= maxRobustSigmaForConvergence)

        let update = EstimateUpdate(
            rawModelOutput: rawAge,
            clampedAge: clampedAge,
            medianVascularAge: robustMedian,
            sampleCount: history.count,
            recentSpread: spread3,
            recentMAD: recent5MAD,
            isConverged: converged,
            beatsUsed: template.beatsUsed,
            input100: input100,
            predictionsHistory: history,
            quality: template.quality
        )

        modelLock.lock()
        latestUpdate = update
        modelLock.unlock()

        return .predicted(update)
    }

    private func median(_ v: [Double]) -> Double {
        guard !v.isEmpty else { return 0 }
        let s = v.sorted()
        return s.count % 2 == 0 ? (s[s.count / 2 - 1] + s[s.count / 2]) * 0.5 : s[s.count / 2]
    }
}
