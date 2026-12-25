import Foundation
import Combine
import QuartzCore

// MARK: - Objective ECG Morphology Validator (Detects CardioLM Autoregressive Token Collapse)

private struct CardioECGMorphologyAssessment: Sendable {
    let isValid: Bool
    let score: Double      // 0.0 (collapsed/noisy) ... 1.0 (textbook crisp P-QRS-T)
    let peakCount: Int
}

private enum CardioECGMorphologyValidator {

    /// Quantitatively separates textbook impulsive P-QRS-T ECG waveforms from blocky / flat-topped /
    /// 25 Hz transposed-conv buzz outputs caused by autoregressive token collapse.
    static func evaluate(
        ecg: [Float],
        codes: [Int32],
        referenceBPM: Double?,
        sampleRateHz: Double = 125.0
    ) -> CardioECGMorphologyAssessment {
        guard ecg.count >= 250, ecg.allSatisfy(\.isFinite) else {
            return CardioECGMorphologyAssessment(isValid: false, score: 0, peakCount: 0)
        }

        // 1. Check for extreme codebook token collapse (e.g. < 5 unique codes out of 100)
        if codes.count == 100 {
            let uniqueCount = Set(codes).count
            if uniqueCount < 5 {
                return CardioECGMorphologyAssessment(isValid: false, score: 0.02, peakCount: 0)
            }
        }

        // Trim ~0.28s boundary edges on both sides
        let trim = min(35, ecg.count / 10)
        let interior = ecg[trim..<(ecg.count - trim)].map(Double.init)
        let n = interior.count
        guard n >= 120 else {
            return CardioECGMorphologyAssessment(isValid: false, score: 0, peakCount: 0)
        }

        let sortedRaw = interior.sorted()
        let lo2 = percentile(sortedRaw, 0.02)
        let hi98 = percentile(sortedRaw, 0.98)
        guard (hi98 - lo2) > 1e-4 else {
            return CardioECGMorphologyAssessment(isValid: false, score: 0, peakCount: 0)
        }

        // Handle upright or inverted dominant R-peak polarity cleanly
        let med = percentile(sortedRaw, 0.50)
        let posExt = percentile(sortedRaw, 0.995) - med
        let negExt = med - percentile(sortedRaw, 0.005)
        let oriented: [Double] = (negExt > posExt * 1.15)
            ? interior.map { -( $0 - med ) }
            : interior.map { $0 - med }

        let orientedSorted = oriented.sorted()
        let peakAmp = percentile(orientedSorted, 0.995)
        guard peakAmp > 1e-4 else {
            return CardioECGMorphologyAssessment(isValid: false, score: 0, peakCount: 0)
        }

        let xn = oriented.map { $0 / peakAmp }

        // 2. Duty cycle >= 45% of R-peak height:
        //    Clean ECG has narrow QRS spikes (< 12% of samples); collapsed square shelves have 22%..50%!
        let duty45 = Double(xn.filter { $0 >= 0.45 }.count) / Double(n)

        // 3. Crest factor & kurtosis (clean ECG is sharply impulsive: kurt >= 5, crest >= 3.0)
        let meanX = xn.reduce(0, +) / Double(n)
        var m2 = 0.0
        var m4 = 0.0
        var maxX = -Double.infinity
        for v in xn {
            if v > maxX { maxX = v }
            let d = v - meanX
            let d2 = d * d
            m2 += d2
            m4 += d2 * d2
        }
        let variance = max(m2 / Double(n), 1e-12)
        let sd = sqrt(variance)
        let crest = maxX / sd
        let kurt = (m4 / Double(n)) / (variance * variance)

        // 4. Baseline high-frequency buzz check (median |2nd difference| outside QRS complexes)
        var baseD2: [Double] = []
        baseD2.reserveCapacity(n)
        for i in 1..<(n - 1) where abs(xn[i]) < 0.35 {
            baseD2.append(abs(xn[i + 1] - 2.0 * xn[i] + xn[i - 1]))
        }
        let hfBuzz: Double
        if baseD2.count >= 30 {
            hfBuzz = percentile(baseD2.sorted(), 0.50)
        } else {
            var allD2 = [Double]()
            allD2.reserveCapacity(n)
            for i in 1..<(n - 1) {
                allD2.append(abs(xn[i + 1] - 2.0 * xn[i] + xn[i - 1]))
            }
            hfBuzz = percentile(allD2.sorted(), 0.50)
        }

        // 5. Distinct narrow R-peaks & rate agreement with measured PPG BPM
        let minGap = max(36, Int((sampleRateHz * 60.0 / 180.0).rounded()))
        var peaks: [Int] = []
        for i in 1..<(n - 1) {
            if xn[i] >= 0.55 && xn[i] >= xn[i - 1] && xn[i] > xn[i + 1] {
                if let last = peaks.last, (i - last) < minGap {
                    if xn[i] > xn[last] { peaks[peaks.count - 1] = i }
                } else {
                    peaks.append(i)
                }
            }
        }

        var widthsMs: [Double] = []
        widthsMs.reserveCapacity(peaks.count)
        for pIdx in peaks {
            let halfH = 0.50 * xn[pIdx]
            var l = pIdx
            while l > 0 && xn[l] > halfH { l -= 1 }
            var r = pIdx
            while r < n - 1 && xn[r] > halfH { r += 1 }
            widthsMs.append(Double(r - l) / sampleRateHz * 1000.0)
        }
        let meanQrsMs = widthsMs.isEmpty ? 999.0 : (widthsMs.reduce(0, +) / Double(widthsMs.count))

        var bpmOK = false
        if peaks.count >= 2 {
            var rrs: [Double] = []
            for k in 1..<peaks.count {
                rrs.append(Double(peaks[k] - peaks[k - 1]) / sampleRateHz)
            }
            let medRR = percentile(rrs.sorted(), 0.50)
            let estBPM = medRR > 0.1 ? (60.0 / medRR) : 0.0
            if let ref = referenceBPM, ref >= 40.0 && ref <= 190.0 {
                bpmOK = abs(estBPM - ref) / ref <= 0.35
            } else {
                bpmOK = (estBPM >= 40.0 && estBPM <= 185.0)
            }
        }

        let sDuty  = clamp01((0.20 - duty45) / 0.14)
        let sQRS   = clamp01((145.0 - meanQrsMs) / 95.0)
        let sBuzz  = clamp01((0.10 - hfBuzz) / 0.08)
        let sKurt  = clamp01((kurt - 3.5) / 10.0)
        let score  = 0.30 * sDuty + 0.30 * sQRS + 0.20 * sBuzz + 0.20 * sKurt

        let passed = peaks.count >= 2
            && duty45 <= 0.17
            && meanQrsMs <= 135.0
            && hfBuzz <= 0.090
            && crest >= 2.8
            && kurt >= 4.2
            && bpmOK

        return CardioECGMorphologyAssessment(isValid: passed, score: score, peakCount: peaks.count)
    }

    private static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let idx = min(sorted.count - 1, max(0, Int((Double(sorted.count - 1) * p).rounded())))
        return sorted[idx]
    }

    private static func clamp01(_ x: Double) -> Double {
        min(1.0, max(0.0, x))
    }
}

// MARK: - Live Bridge between 30 Hz Optical PPG and OmniCardio ECG / ABP Inference

/// Stage 3 Fix 1 Hardened Monitor ViewModel:
/// 1. Validates generated ECG morphology (rejects blocky/noisy token collapse like square-wave buzz).
/// 2. Self-healing live retry: if the first 4s window produces a collapsed ECG, ABP starts scrolling
///    immediately while ECG automatically retries on a 1.5s-shifted clean PPG window (up to 3 live attempts).
/// 3. Continuous wall-clock 20 Hz looping playback (exact 125 samples/sec) — NEVER freezes at 70% on any
///    measurement duration (8s, 15s, 20s, 30s, or 60s).
/// 4. Optimal-window refinement at 100% is forced whenever ECG wasn't validated, and never downgrades a valid ECG.
@MainActor
final class CardioMonitorViewModel: ObservableObject {
    // Live LCD display streams
    @Published private(set) var ppg: [Float] = []
    @Published private(set) var ppgTimestamps: [TimeInterval] = []
    @Published private(set) var ecg: [Float] = []
    @Published private(set) var abp: [Float] = []

    // Canonical aligned 500-sample (125 Hz, 4.0 s) inference outputs for storage & inspection
    @Published private(set) var canonicalPPG: [Float] = []
    @Published private(set) var canonicalECG: [Float] = []
    @Published private(set) var canonicalABP: [Float] = []

    @Published private(set) var isInferring = false
    @Published private(set) var inferenceComplete = false
    @Published private(set) var wasRefinedWithOptimalWindow = false
    @Published private(set) var inferenceMessage = "FINGER SCAN"
    @Published private(set) var inferenceDuration: TimeInterval = 0
    @Published private(set) var abpMetrics: CardioABPMetrics?
    @Published private(set) var ecgCodes: [Int32] = []
    @Published private(set) var abpCodes: [Int32] = []

    let modelSampleRate: Double = 125
    private let modelWindowCount = 500
    private let maxLiveInferenceAttempts = 3
    private let recordingSettleGraceSec: TimeInterval = 0.50
    private let retryCooldownSec: TimeInterval = 1.50

    private var samples: [(time: TimeInterval, value: Float)] = []
    private var rawOpticalSamples: [(time: TimeInterval, value: Double)] = []
    private var sampleQualities: [Double] = []
    private var recordingFirstSampleTime: TimeInterval? = nil
    private var lastInferenceTriggerTime: TimeInterval = -1000.0
    private var liveInferenceAttempts: Int = 0
    private var latestReferenceBPM: Double? = nil

    private var liveInferenceQuality: Double = 0.0
    private var liveInferenceHadOverPress: Bool = false
    private var bestECGMorphologyScore: Double = -1.0
    private var isECGMorphologyValid: Bool = false

    // Smooth hardware-PTS -> display clock anchor (eliminates main-thread burst bunching)
    private var displayPTSAnchor: TimeInterval? = nil
    private var displayMediaAnchor: TimeInterval? = nil

    // Shared playback loops (ABP can animate immediately even while ECG self-heals on retry!)
    private var activeECGLoop: [Float] = []
    private var activeABPLoop: [Float] = []

    private var inferenceService: CardioInferenceService?
    private var activeReadingID = UUID()
    private var inferenceTask: Task<Void, Never>?
    private var playbackTask: Task<Void, Never>?

    var statusText: String {
        if isInferring { return "AI INFERENCE" }
        if inferenceComplete { return "LIVE · SYNCED" }
        return "FINGER SCAN"
    }

    /// Called by ScanFlowCoordinator's armForReading lifecycle hook.
    func beginReading() {
        activeReadingID = UUID()
        inferenceTask?.cancel()
        playbackTask?.cancel()
        inferenceTask = nil
        playbackTask = nil
        samples.removeAll(keepingCapacity: true)
        rawOpticalSamples.removeAll(keepingCapacity: true)
        sampleQualities.removeAll(keepingCapacity: true)
        recordingFirstSampleTime = nil
        lastInferenceTriggerTime = -1000.0
        liveInferenceAttempts = 0
        latestReferenceBPM = nil
        displayPTSAnchor = nil
        displayMediaAnchor = nil
        liveInferenceQuality = 0.0
        liveInferenceHadOverPress = false
        bestECGMorphologyScore = -1.0
        isECGMorphologyValid = false
        activeECGLoop.removeAll(keepingCapacity: true)
        activeABPLoop.removeAll(keepingCapacity: true)
        isInferring = false
        inferenceComplete = false
        wasRefinedWithOptimalWindow = false
        inferenceMessage = "FINGER SCAN"
        inferenceDuration = 0
        ppg.removeAll(keepingCapacity: true)
        ppgTimestamps.removeAll(keepingCapacity: true)
        ecg.removeAll(keepingCapacity: true)
        abp.removeAll(keepingCapacity: true)
        canonicalPPG.removeAll(keepingCapacity: true)
        canonicalECG.removeAll(keepingCapacity: true)
        canonicalABP.removeAll(keepingCapacity: true)
        ecgCodes.removeAll(keepingCapacity: true)
        abpCodes.removeAll(keepingCapacity: true)
        abpMetrics = nil
    }

    /// Feeds raw locked-channel optical samples with hardware PTS for clean zero-phase OmniCardio input.
    func ingestRawOptical(
        timestamp: TimeInterval,
        rawOptical: Double,
        phase: PPGPipelinePhase,
        signalQuality: Double,
        isOverPressed: Bool
    ) {
        guard rawOptical.isFinite else { return }
        // Keep collecting until we have a validated ECG (or hit max live attempts)
        guard !isECGMorphologyValid, liveInferenceAttempts < maxLiveInferenceAttempts else { return }
        guard phase == .recording, signalQuality >= 0.30, !isOverPressed else {
            rawOpticalSamples.removeAll(keepingCapacity: true)
            return
        }
        if let last = rawOpticalSamples.last, timestamp <= last.time { return }
        rawOpticalSamples.append((timestamp, rawOptical))
        // Keep sliding ~6.0s rolling window so retries always grab the freshest clean 4.15s segment
        while let first = rawOpticalSamples.first, timestamp - first.time > 6.2 {
            rawOpticalSamples.removeFirst()
        }
    }

    /// Feeds the live causal-filter output for the LCD PPG trace and triggers live/retry OmniCardio inference.
    func ingest(
        timestamp: TimeInterval,
        normalizedSample: Float,
        phase: PPGPipelinePhase,
        signalQuality: Double,
        isOverPressed: Bool,
        referenceBPM: Double? = nil
    ) {
        guard normalizedSample.isFinite else { return }
        if let referenceBPM, referenceBPM.isFinite, referenceBPM >= 35, referenceBPM <= 210 {
            latestReferenceBPM = referenceBPM
        }

        // Map hardware PTS onto CACurrentMediaTime() display timeline without main-thread jitter
        let nowMedia = CACurrentMediaTime()
        let displayTimestamp: TimeInterval
        if let pts0 = displayPTSAnchor, let media0 = displayMediaAnchor,
           timestamp > pts0 - 1.0 {
            let projected = media0 + (timestamp - pts0)
            if abs(nowMedia - projected) > 0.35 {
                displayPTSAnchor = timestamp
                displayMediaAnchor = nowMedia
                displayTimestamp = nowMedia
            } else {
                displayTimestamp = projected
            }
        } else {
            displayPTSAnchor = timestamp
            displayMediaAnchor = nowMedia
            displayTimestamp = nowMedia
        }

        ppg.append(min(0.98, max(0.02, 0.5 + normalizedSample * 0.48)))
        ppgTimestamps.append(displayTimestamp)
        while let first = ppgTimestamps.first, displayTimestamp - first > 5.5 {
            ppgTimestamps.removeFirst()
            ppg.removeFirst()
        }

        if isOverPressed {
            liveInferenceHadOverPress = true
        }

        // Stop triggering new live runs once ECG morphology is verified clean (or attempt cap reached)
        guard !isECGMorphologyValid, !isInferring, liveInferenceAttempts < maxLiveInferenceAttempts else {
            return
        }

        guard phase == .recording, signalQuality >= 0.30, !isOverPressed else {
            recordingFirstSampleTime = nil
            samples.removeAll(keepingCapacity: true)
            rawOpticalSamples.removeAll(keepingCapacity: true)
            sampleQualities.removeAll(keepingCapacity: true)
            return
        }

        if recordingFirstSampleTime == nil {
            recordingFirstSampleTime = timestamp
        }
        // Let AE/AWB lock settle for 0.50s after `.recording` begins before collecting the 1st model window
        if let recStart = recordingFirstSampleTime, (timestamp - recStart) < recordingSettleGraceSec {
            return
        }

        if let last = samples.last, timestamp <= last.time { return }
        samples.append((timestamp, normalizedSample))
        sampleQualities.append(signalQuality)
        while let first = samples.first, timestamp - first.time > 5.5 {
            samples.removeFirst()
            if !sampleQualities.isEmpty { sampleQualities.removeFirst() }
        }

        // Enforce 1.5s shift between live retry attempts so CardioLM sees a fresh PPG token phase
        if liveInferenceAttempts > 0, (timestamp - lastInferenceTriggerTime) < retryCooldownSec {
            return
        }

        guard let first = samples.first, timestamp - first.time >= 4.15,
              samples.count >= 105 else { return }

        // Build clean zero-phase 0.5–4.8 Hz Catmull-Rom 125 Hz window from the newest 4.15s of raw optical data
        let window: [Float]
        let rawReadySpan = (rawOpticalSamples.last?.time ?? 0) - (rawOpticalSamples.first?.time ?? 0)
        if rawOpticalSamples.count >= 100, rawReadySpan >= 4.05,
           let cleanRawWindow = PPGSignalResampler.buildClean125HzModelWindow(
               timestamps: rawOpticalSamples.map(\.time),
               rawOptical: rawOpticalSamples.map(\.value),
               targetCount: modelWindowCount,
               targetHz: modelSampleRate,
               highHz: 4.8
           ) {
            window = cleanRawWindow
        } else {
            let winStart = max(first.time, timestamp - 4.05)
            window = makeModelWindow(from: samples, start: winStart)
        }

        guard window.count == modelWindowCount,
              window.allSatisfy(\.isFinite) else { return }

        let avgWindowQuality = sampleQualities.isEmpty
            ? signalQuality
            : sampleQualities.reduce(0, +) / Double(sampleQualities.count)

        liveInferenceAttempts += 1
        lastInferenceTriggerTime = timestamp
        let readingID = activeReadingID
        let refBPM = latestReferenceBPM
        isInferring = true
        inferenceMessage = liveInferenceAttempts == 1 ? "ECG / ABP · ONE WINDOW" : "ECG / ABP · REFINING"

        inferenceTask = Task { [weak self] in
            guard let self else { return }
            do {
                let service = try await self.resolveService(for: readingID)
                let result = try await service.infer(ppgWindow: window)
                guard self.activeReadingID == readingID else { return }

                try self.applyInferenceResult(
                    ppgWindow: window,
                    result: result,
                    windowQuality: avgWindowQuality,
                    referenceBPM: refBPM,
                    readingID: readingID,
                    refined: false,
                    startPlayback: true
                )
            } catch is CancellationError {
                guard self.activeReadingID == readingID else { return }
                self.isInferring = false
            } catch {
                guard self.activeReadingID == readingID else { return }
                self.isInferring = false
                if !self.inferenceComplete {
                    self.inferenceMessage = "INFERENCE UNAVAILABLE"
                }
            }
        }
    }

    // MARK: - Stage 2: Phase 7B Optimal-Window Refinement (Runs During Analyzing)

    func refineWithOptimalWindowIfNeeded(
        frames: [CameraDiagnosticsRecorder.CameraFrameRecord],
        phase7B: Phase7BAnalysisResult?
    ) async {
        if let pending = inferenceTask {
            await pending.value
        }

        // Skip redundant optimal-window CoreML re-run whenever live inference ALREADY produced
        // a validated, crisp ECG + ABP with acceptable signal quality (>= 0.45).
        let liveAlreadyStrong = inferenceComplete
            && isECGMorphologyValid
            && canonicalECG.count == modelWindowCount
            && canonicalABP.count == modelWindowCount
            && abpMetrics != nil
            && liveInferenceQuality >= 0.45
            && !liveInferenceHadOverPress

        if liveAlreadyStrong || Task.isCancelled {
            return
        }

        guard let optWin = phase7B?.optimalWindow,
              optWin.windowScore >= 0.45,
              let optimalPPG = Self.extractOptimalModelWindow(frames: frames, optimalWindow: optWin),
              optimalPPG.count == modelWindowCount,
              optimalPPG.allSatisfy(\.isFinite) else {
            return
        }

        let readingID = activeReadingID
        let refBPM = phase7B?.variability.meanBPM ?? latestReferenceBPM
        isInferring = true
        inferenceMessage = "REFINING OPTIMAL WINDOW"

        do {
            try Task.checkCancellation()
            let service = try await resolveService(for: readingID)
            try Task.checkCancellation()
            let result = try await service.infer(ppgWindow: optimalPPG)
            guard !Task.isCancelled, activeReadingID == readingID else { return }

            try applyInferenceResult(
                ppgWindow: optimalPPG,
                result: result,
                windowQuality: max(liveInferenceQuality, optWin.windowScore),
                referenceBPM: refBPM,
                readingID: readingID,
                refined: true,
                startPlayback: false
            )
        } catch {
            if activeReadingID == readingID {
                isInferring = false
            }
        }
    }

    func makeCompletedBundle(
        report: VascularScanReport,
        phase7B: Phase7BAnalysisResult?
    ) -> CompletedScanBundle {
        CompletedScanBundle(
            report: report,
            phase7B: phase7B,
            livePPG: ppg,
            canonicalPPG500: canonicalPPG,
            aiECG500: canonicalECG,
            aiABP500: canonicalABP,
            abpMetrics: abpMetrics,
            wasRefinedWithOptimalWindow: wasRefinedWithOptimalWindow
        )
    }

    // MARK: - Validated Result Application & Continuous 20 Hz Looping Playback

    private func applyInferenceResult(
        ppgWindow: [Float],
        result: CardioInferenceSnapshot,
        windowQuality: Double,
        referenceBPM: Double?,
        readingID: UUID,
        refined: Bool,
        startPlayback: Bool
    ) throws {
        guard result.ecg.count == modelWindowCount,
              result.abp.count == modelWindowCount,
              result.ecg.allSatisfy(\.isFinite),
              result.abp.allSatisfy(\.isFinite) else {
            throw CardioPipelineError.invalidModelOutput("ECG / ABP output must contain 500 finite samples.")
        }

        let ecgCheck = CardioECGMorphologyValidator.evaluate(
            ecg: result.ecg,
            codes: result.ecgCodes,
            referenceBPM: referenceBPM,
            sampleRateHz: modelSampleRate
        )
        let candidateABP = try? CardioABPMetrics(waveformMMHg: result.abp, sampleRateHz: modelSampleRate)

        isInferring = false
        inferenceDuration = result.inferenceDuration

        // Protect an already-valid crisp ECG from ever being overwritten by a worse/collapsed pass
        let shouldAcceptECG: Bool = {
            if isECGMorphologyValid && !ecgCheck.isValid { return false }
            if ecgCheck.isValid && !isECGMorphologyValid { return true }
            return ecgCheck.score >= bestECGMorphologyScore
        }()

        // Always update ABP if valid (or if we don't have one yet)
        if candidateABP != nil || canonicalABP.isEmpty {
            canonicalABP = result.abp
            abpCodes = result.abpCodes
            abpMetrics = candidateABP ?? abpMetrics
            if canonicalPPG.isEmpty || shouldAcceptECG {
                canonicalPPG = ppgWindow
            }
        }

        if shouldAcceptECG {
            bestECGMorphologyScore = ecgCheck.score
            isECGMorphologyValid = ecgCheck.isValid
            canonicalPPG = ppgWindow
            canonicalECG = result.ecg
            ecgCodes = result.ecgCodes
            liveInferenceQuality = windowQuality
            if refined { wasRefinedWithOptimalWindow = true }
        }

        // Only mark fully complete when ECG is valid OR we've exhausted live retries / finished optimal refinement
        let hasUsableFallback = (liveInferenceAttempts >= maxLiveInferenceAttempts) || refined
        let canDisplayECG = isECGMorphologyValid || (hasUsableFallback && canonicalECG.count == modelWindowCount)

        if canDisplayECG || !canonicalABP.isEmpty {
            inferenceComplete = isECGMorphologyValid || hasUsableFallback
            inferenceMessage = isECGMorphologyValid ? "AI-EST. · SYNCED" : "AI-EST. · REFINING"

            let ecgSource = canDisplayECG ? canonicalECG : []
            let abpSource = canonicalABP

            if ecgSource.count == modelWindowCount && abpSource.count == modelWindowCount {
                let seamless = Self.makeSeamlessDisplayLoops(ecg: ecgSource, abp: abpSource)
                activeECGLoop = seamless.ecgLoop
                activeABPLoop = seamless.abpLoop
            } else if abpSource.count == modelWindowCount {
                // While ECG self-heals on next shifted window, keep ABP scrolling cleanly instead of freezing!
                let abpOnly = Self.makeSeamlessABPLoop(abp: abpSource)
                activeECGLoop = []
                activeABPLoop = abpOnly
            }

            if !activeECGLoop.isEmpty {
                ecg = Self.sampleCircularWindow(activeECGLoop, offset: 0, count: modelWindowCount)
            }
            if !activeABPLoop.isEmpty {
                abp = Self.sampleCircularWindow(activeABPLoop, offset: 0, count: modelWindowCount)
            }

            if startPlayback {
                startContinuousSynchronizedPlayback(readingID: readingID)
            }
        }
    }

    private func resolveService(for readingID: UUID) async throws -> CardioInferenceService {
        if let existing = inferenceService {
            return existing
        }
        let created = try await Task.detached(priority: .userInitiated) {
            try CardioInferenceService()
        }.value
        try Task.checkCancellation()
        guard activeReadingID == readingID else {
            throw CancellationError()
        }
        inferenceService = created
        return created
    }

    /// Continuous wall-clock 20 Hz synchronized playback at exact 125 samples/sec.
    /// NEVER stops early at 70% regardless of scan duration (8s, 15s, 20s, 30s, or 60s).
    private func startContinuousSynchronizedPlayback(readingID: UUID) {
        playbackTask?.cancel()
        guard !activeABPLoop.isEmpty || !activeECGLoop.isEmpty else { return }

        let startTime = CACurrentMediaTime()
        playbackTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled && self.activeReadingID == readingID {
                let elapsed = max(0.0, CACurrentMediaTime() - startTime)
                let sampleCursor = Int((elapsed * self.modelSampleRate).rounded())

                if !self.activeECGLoop.isEmpty {
                    let offset = sampleCursor % self.activeECGLoop.count
                    self.ecg = Self.sampleCircularWindow(
                        self.activeECGLoop,
                        offset: offset,
                        count: self.modelWindowCount
                    )
                }
                if !self.activeABPLoop.isEmpty {
                    let offset = sampleCursor % self.activeABPLoop.count
                    self.abp = Self.sampleCircularWindow(
                        self.activeABPLoop,
                        offset: offset,
                        count: self.modelWindowCount
                    )
                }

                // 20 Hz smooth sweep (50ms) matching live PPG velocity right above it
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            if self.activeReadingID == readingID {
                self.playbackTask = nil
            }
        }
    }

    func fingerRemoved() {
        activeReadingID = UUID()
        inferenceTask?.cancel()
        playbackTask?.cancel()
        inferenceTask = nil
        playbackTask = nil
        samples.removeAll(keepingCapacity: true)
        rawOpticalSamples.removeAll(keepingCapacity: true)
        sampleQualities.removeAll(keepingCapacity: true)
        recordingFirstSampleTime = nil
        lastInferenceTriggerTime = -1000.0
        liveInferenceAttempts = 0
        displayPTSAnchor = nil
        displayMediaAnchor = nil
        isInferring = false
        inferenceComplete = false
        isECGMorphologyValid = false
        bestECGMorphologyScore = -1.0
        activeECGLoop.removeAll(keepingCapacity: true)
        activeABPLoop.removeAll(keepingCapacity: true)
        inferenceMessage = "FINGER SCAN"
        ppg.removeAll(keepingCapacity: true)
        ppgTimestamps.removeAll(keepingCapacity: true)
        ecg.removeAll(keepingCapacity: true)
        abp.removeAll(keepingCapacity: true)
        canonicalPPG.removeAll(keepingCapacity: true)
        canonicalECG.removeAll(keepingCapacity: true)
        canonicalABP.removeAll(keepingCapacity: true)
        ecgCodes.removeAll(keepingCapacity: true)
        abpCodes.removeAll(keepingCapacity: true)
        abpMetrics = nil
    }

    func stop(preservingLatestResult: Bool = false) {
        if !preservingLatestResult {
            activeReadingID = UUID()
            inferenceTask?.cancel()
            inferenceTask = nil
        }
        playbackTask?.cancel()
        playbackTask = nil
        isInferring = false
        displayPTSAnchor = nil
        displayMediaAnchor = nil
        if !preservingLatestResult {
            ppg.removeAll()
            ppgTimestamps.removeAll()
            ecg.removeAll()
            abp.removeAll()
            canonicalPPG.removeAll()
            canonicalECG.removeAll()
            canonicalABP.removeAll()
            activeECGLoop.removeAll()
            activeABPLoop.removeAll()
            ecgCodes.removeAll()
            abpCodes.removeAll()
            abpMetrics = nil
            inferenceComplete = false
            isECGMorphologyValid = false
            bestECGMorphologyScore = -1.0
            liveInferenceAttempts = 0
            wasRefinedWithOptimalWindow = false
            inferenceMessage = "FINGER SCAN"
        }
        samples.removeAll()
        rawOpticalSamples.removeAll()
        sampleQualities.removeAll()
        recordingFirstSampleTime = nil
    }

    // MARK: - Window Resampling & Baseline-Safe Seamless Loop Helpers

    private func makeModelWindow(
        from source: [(time: TimeInterval, value: Float)],
        start: TimeInterval
    ) -> [Float] {
        guard source.count >= 2, let last = source.last, last.time - start >= 4.0 else { return [] }
        var output = [Float](repeating: 0, count: modelWindowCount)
        var right = 1
        for index in 0..<modelWindowCount {
            let targetTime = start + Double(index) / modelSampleRate
            while right < source.count - 1 && source[right].time < targetTime { right += 1 }
            let left = max(0, right - 1)
            let a = source[left]
            let b = source[right]
            let span = max(0.000_001, b.time - a.time)
            let fraction = Float(min(1, max(0, (targetTime - a.time) / span)))
            let filtered = a.value + (b.value - a.value) * fraction
            output[index] = min(0.98, max(0.02, 0.5 + filtered * 0.48))
        }
        return output
    }

    private static func extractOptimalModelWindow(
        frames: [CameraDiagnosticsRecorder.CameraFrameRecord],
        optimalWindow: PPGSignalResampler.QualityWindowResult
    ) -> [Float]? {
        guard let uniform125 = PPGSignalResampler.resampleToUniformGrid(
            frames: frames,
            targetHz: 125.0,
            highHz: 4.8
        ) else {
            return nil
        }
        let bvp = uniform125.filteredBVP
        guard bvp.count >= 500 else { return nil }

        let centerSec = 0.5 * (optimalWindow.startSec + optimalWindow.endSec)
        let desiredStart = Int(((centerSec - 2.0) * 125.0).rounded())
        let startIdx = max(0, min(bvp.count - 500, desiredStart))
        let slice = Array(bvp[startIdx..<(startIdx + 500)])
        return PPGSignalResampler.normalizeToModelRange(slice)
    }

    private static func makeSeamlessABPLoop(abp: [Float]) -> [Float] {
        let n = abp.count
        guard n >= 260 else { return abp }
        let trim = 38
        let interiorEnd = n - trim
        let interior = Array(abp[trim..<interiorEnd])
        let sorted = interior.sorted()
        let p15 = sorted[Int(Double(sorted.count - 1) * 0.15)]
        let p85 = sorted[Int(Double(sorted.count - 1) * 0.85)]
        let thresh = p15 + (p85 - p15) * 0.58

        var peaks: [Int] = []
        let minGap = 42
        for i in (trim + 1)..<(interiorEnd - 1) {
            let v = abp[i]
            guard v >= thresh && v >= abp[i - 1] && v > abp[i + 1] else { continue }
            if let last = peaks.last, i - last < minGap {
                if v > abp[last] { peaks[peaks.count - 1] = i }
            } else {
                peaks.append(i)
            }
        }
        var troughs: [Int] = []
        if peaks.count >= 2 {
            for pair in zip(peaks, peaks.dropFirst()) {
                if let tIdx = (pair.0...pair.1).min(by: { abp[$0] < abp[$1] }) {
                    troughs.append(tIdx)
                }
            }
        }
        let startIdx = (troughs.first != nil && troughs.last != nil && (troughs.last! - troughs.first!) >= 150) ? troughs.first! : trim
        let endIdx   = (troughs.first != nil && troughs.last != nil && (troughs.last! - troughs.first!) >= 150) ? troughs.last! : interiorEnd
        var loop = Array(abp[startIdx..<endIdx])
        applyWrapBlend(&loop, blendCount: 6)
        return loop
    }

    private static func makeSeamlessDisplayLoops(
        ecg: [Float],
        abp: [Float]
    ) -> (ecgLoop: [Float], abpLoop: [Float]) {
        let n = min(ecg.count, abp.count)
        guard n >= 260 else { return (ecg, abp) }

        let trim = 38
        let interiorEnd = n - trim
        let interior = Array(abp[trim..<interiorEnd])
        let sorted = interior.sorted()
        let p15 = sorted[Int(Double(sorted.count - 1) * 0.15)]
        let p85 = sorted[Int(Double(sorted.count - 1) * 0.85)]
        let thresh = p15 + (p85 - p15) * 0.58

        let sortedECG = ecg[trim..<interiorEnd].sorted()
        let ecgBaseline = sortedECG[sortedECG.count / 2]

        var peaks: [Int] = []
        let minGap = 42
        for i in (trim + 1)..<(interiorEnd - 1) {
            let v = abp[i]
            guard v >= thresh && v >= abp[i - 1] && v > abp[i + 1] else { continue }
            if let last = peaks.last, i - last < minGap {
                if v > abp[last] { peaks[peaks.count - 1] = i }
            } else {
                peaks.append(i)
            }
        }

        var quietCuts: [Int] = []
        if peaks.count >= 2 {
            for pair in zip(peaks, peaks.dropFirst()) {
                if let tIdx = (pair.0...pair.1).min(by: { abp[$0] < abp[$1] }) {
                    let lo = max(trim, tIdx - 8)
                    let hi = min(interiorEnd - 1, tIdx + 8)
                    let bestIdx = (lo...hi).min(by: { abs(ecg[$0] - ecgBaseline) < abs(ecg[$1] - ecgBaseline) }) ?? tIdx
                    quietCuts.append(bestIdx)
                }
            }
        }

        let startIdx: Int
        let endIdx: Int
        if let firstC = quietCuts.first, let lastC = quietCuts.last, lastC - firstC >= 150 {
            startIdx = firstC
            endIdx = lastC
        } else {
            startIdx = trim
            endIdx = interiorEnd
        }

        var ecgLoop = Array(ecg[startIdx..<endIdx])
        var abpLoop = Array(abp[startIdx..<endIdx])
        applyWrapBlend(&ecgLoop, blendCount: 6)
        applyWrapBlend(&abpLoop, blendCount: 6)
        return (ecgLoop, abpLoop)
    }

    private static func applyWrapBlend(_ loop: inout [Float], blendCount: Int) {
        let n = loop.count
        guard n > blendCount * 3, blendCount >= 2 else { return }
        let target = loop[0]
        let tailStart = n - blendCount
        for k in 0..<blendCount {
            let alpha = Float(k + 1) / Float(blendCount + 1)
            let idx = tailStart + k
            loop[idx] = loop[idx] * (1.0 - alpha) + target * alpha
        }
    }

    private static func sampleCircularWindow(_ loop: [Float], offset: Int, count: Int) -> [Float] {
        guard !loop.isEmpty, count > 0 else { return [] }
        let m = loop.count
        let start = ((offset % m) + m) % m
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            out[i] = loop[(start + i) % m]
        }
        return out
    }
}
