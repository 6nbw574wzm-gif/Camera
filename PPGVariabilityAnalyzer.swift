import Foundation

/// Phase 7B 双轨 IBI、超短时 PRV (RMSSD)、Poincaré 散点与脉搏规律度分析器
/// - 严格同时保留 rawIBIMs、artifactFlags、cleanedIBIMs，不静默丢弃异常间期
/// - 30 秒短测仅输出 RMSSD，SDNN 仅在 >= 55 秒有效记录解锁
/// - 规律度仅表达脉搏间期规律性（Steady / Variable / Insufficient data），绝不做心律失常诊断宣称
enum PPGVariabilityAnalyzer {

    static let supportedSites: [String] = ["fingertip"]

    enum IBIArtifactFlag: String, Codable, Sendable {
        case normal
        case ectopicOrShort = "ectopic_or_short"
        case missedOrLong = "missed_or_long"
        case motionArtifact = "motion_artifact"
        case insufficient
    }

    enum RhythmRegularityStatus: String, Codable, Sendable {
        case steady
        case variable
        case insufficientData = "insufficient_data"
    }

    struct PoincarePoint: Codable, Sendable {
        let ibiN: Double
        let ibiNPlus1: Double

        enum CodingKeys: String, CodingKey {
            case ibiN = "ibi_n"
            case ibiNPlus1 = "ibi_n1"
        }
    }

    struct VariabilityResult: Codable, Sendable {
        let peakTimesSec: [Double]
        let rawIBIMs: [Double]
        let artifactFlags: [IBIArtifactFlag]
        let cleanedIBIMs: [Double]
        let artifactRatio: Double
        let meanBPM: Double?
        let rmssdMs: Double?
        let sdnnMs: Double?           // 仅 >= 55s 解锁，30s 短测为 nil
        let pnn50Percent: Double?
        let poincareSD1Ms: Double?
        let poincareSD2Ms: Double?
        let poincarePoints: [PoincarePoint]
        let rhythmRegularity: RhythmRegularityStatus
        let unavailabilityReason: String?

        enum CodingKeys: String, CodingKey {
            case peakTimesSec = "peak_times_sec"
            case rawIBIMs = "raw_ibi_ms"
            case artifactFlags = "artifact_flags"
            case cleanedIBIMs = "cleaned_ibi_ms"
            case artifactRatio = "artifact_ratio"
            case meanBPM = "mean_bpm"
            case rmssdMs = "rmssd_ms"
            case sdnnMs = "sdnn_ms"
            case pnn50Percent = "pnn50_percent"
            case poincareSD1Ms = "poincare_sd1_ms"
            case poincareSD2Ms = "poincare_sd2_ms"
            case poincarePoints = "poincare_points"
            case rhythmRegularity = "rhythm_regularity"
            case unavailabilityReason = "unavailability_reason"
        }
    }

    static func analyze(
        signal: PPGSignalResampler.UniformSignal,
        imuSamples: [MotionDiagnosticsRecorder.MotionSample]
    ) -> VariabilityResult {
        let bvp = signal.filteredBVP
        let fs = signal.sampleRateHz
        guard bvp.count >= Int(fs * 4.0) else {
            return emptyResult(reason: "recording_too_short")
        }

        // 1. Robust MAD/prominence sub-frame parabolic peak detection + adaptive refractory guard
        let sorted = bvp.sorted()
        let med = sorted[sorted.count / 2]
        let absDevs = bvp.map { abs($0 - med) }.sorted()
        let mad = absDevs[absDevs.count / 2]
        let meanVal = bvp.reduce(0, +) / Double(bvp.count)
        let stdVal = sqrt(max(1e-12, bvp.reduce(0.0) { $0 + ($1 - meanVal) * ($1 - meanVal) } / Double(bvp.count)))
        let robustScale = max(1.4826 * mad, stdVal * 0.40, 1e-6)
        let thresh = med + robustScale * 0.32
        let minProm = robustScale * 0.22
        let promRad = max(3, Int(round(fs * 0.14)))

        // Estimate fundamental beat period via autocorrelation to guard against dicrotic double-counting
        let estPeriodSec = estimateFundamentalPeriodSec(bvp: bvp, fs: fs)
        let minRefractorySec = max(0.36, min(0.58, estPeriodSec * 0.56))

        var peaks: [Double] = []
        var i = 2
        while i < bvp.count - 2 {
            if bvp[i] > thresh && bvp[i] >= bvp[i - 1] && bvp[i] > bvp[i + 1] {
                let lo = max(0, i - promRad)
                let hi = min(bvp.count - 1, i + promRad)
                let leftMin = bvp[lo...i].min() ?? bvp[i]
                let rightMin = bvp[i...hi].min() ?? bvp[i]
                let prominence = bvp[i] - max(leftMin, rightMin)
                guard prominence >= minProm else {
                    i += 1
                    continue
                }

                let y0 = bvp[i - 1], y1 = bvp[i], y2 = bvp[i + 1]
                let denom = y0 - 2.0 * y1 + y2
                var delta = abs(denom) > 1e-12 ? (0.5 * (y0 - y2) / denom) : 0.0
                delta = max(-0.5, min(0.5, delta))
                let pTime = (Double(i) + delta) / fs
                if let last = peaks.last {
                    if (pTime - last) >= minRefractorySec {
                        peaks.append(pTime)
                    } else {
                        let lastIdx = min(bvp.count - 1, max(0, Int(round(last * fs))))
                        if bvp[i] > bvp[lastIdx] {
                            peaks[peaks.count - 1] = pTime
                        }
                    }
                } else {
                    peaks.append(pTime)
                }
            }
            i += 1
        }

        guard peaks.count >= 4 else {
            return emptyResult(reason: "insufficient_peaks")
        }

        // 2. 双轨 IBI 提取与异常标记
        var rawIBI: [Double] = []
        rawIBI.reserveCapacity(peaks.count - 1)
        for k in 0..<(peaks.count - 1) {
            rawIBI.append((peaks[k + 1] - peaks[k]) * 1000.0)
        }

        let sortedIBI = rawIBI.sorted()
        let medIBI = sortedIBI[sortedIBI.count / 2]

        var flags: [IBIArtifactFlag] = []
        var cleaned: [Double] = []
        flags.reserveCapacity(rawIBI.count)

        for k in 0..<rawIBI.count {
            let ibi = rawIBI[k]
            let tStart = peaks[k]
            let tEnd = peaks[k + 1]
            let maxAcc = imuSamples.filter { $0.relativeTimeSec >= tStart && $0.relativeTimeSec <= tEnd }
                .map(\.accMagnitudeG)
                .max() ?? 0.0

            if maxAcc > 0.25 {
                flags.append(.motionArtifact)
            } else if ibi < 350.0 || ibi < medIBI * 0.80 {
                flags.append(.ectopicOrShort)
            } else if ibi > 1500.0 || ibi > medIBI * 1.25 {
                flags.append(.missedOrLong)
            } else {
                flags.append(.normal)
                cleaned.append(ibi)
            }
        }

        let artifactRatio = Double(rawIBI.count - cleaned.count) / Double(max(1, rawIBI.count))
        let meanBPM: Double? = cleaned.count >= 3 ? (60000.0 / (cleaned.reduce(0, +) / Double(cleaned.count))) : nil

        // 3. 仅使用连续正常拍对计算 RMSSD / pNN50 / Poincaré
        var diffs: [Double] = []
        var poincare: [PoincarePoint] = []
        for k in 0..<(rawIBI.count - 1) {
            if flags[k] == .normal && flags[k + 1] == .normal {
                let d = rawIBI[k + 1] - rawIBI[k]
                diffs.append(d)
                poincare.append(PoincarePoint(ibiN: rawIBI[k], ibiNPlus1: rawIBI[k + 1]))
            }
        }

        var rmssd: Double? = nil
        var pnn50: Double? = nil
        var sd1: Double? = nil
        var sd2: Double? = nil
        var unavailReason: String? = nil

        if artifactRatio > 0.15 {
            unavailReason = "artifact_ratio_exceeded"
        } else if diffs.count < 5 {
            unavailReason = "insufficient_clean_pairs"
        } else {
            let sqMean = diffs.reduce(0.0) { $0 + $1 * $1 } / Double(diffs.count)
            rmssd = sqrt(max(0.0, sqMean))
            let over50 = diffs.filter { abs($0) > 50.0 }.count
            pnn50 = Double(over50) / Double(diffs.count) * 100.0

            // Poincaré SD1 / SD2
            let diffMean = diffs.reduce(0, +) / Double(diffs.count)
            let diffVar = diffs.reduce(0.0) { $0 + ($1 - diffMean) * ($1 - diffMean) } / Double(diffs.count)
            sd1 = sqrt(max(0.0, diffVar * 0.5))

            let sums = poincare.map { $0.ibiN + $0.ibiNPlus1 }
            let sumMean = sums.reduce(0, +) / Double(sums.count)
            let sumVar = sums.reduce(0.0) { $0 + ($1 - sumMean) * ($1 - sumMean) } / Double(sums.count)
            sd2 = sqrt(max(0.0, sumVar * 0.5))
        }

        // SDNN 仅在 >= 55 秒记录解锁
        var sdnn: Double? = nil
        if signal.durationSec >= 55.0 && cleaned.count >= 20 && artifactRatio <= 0.15 {
            let m = cleaned.reduce(0, +) / Double(cleaned.count)
            let v = cleaned.reduce(0.0) { $0 + ($1 - m) * ($1 - m) } / Double(cleaned.count)
            sdnn = sqrt(max(0.0, v))
        }

        // 4. 脉搏间期规律度（Steady / Variable / Insufficient data）
        let rhythm: RhythmRegularityStatus
        if cleaned.count < 5 || artifactRatio > 0.25 {
            rhythm = .insufficientData
        } else {
            let m = cleaned.reduce(0, +) / Double(cleaned.count)
            let sd = sqrt(cleaned.reduce(0.0) { $0 + ($1 - m) * ($1 - m) } / Double(cleaned.count))
            let cv = sd / max(1.0, m)
            rhythm = (cv < 0.08 && artifactRatio <= 0.10) ? .steady : .variable
        }

        return VariabilityResult(
            peakTimesSec: peaks,
            rawIBIMs: rawIBI,
            artifactFlags: flags,
            cleanedIBIMs: cleaned,
            artifactRatio: artifactRatio,
            meanBPM: meanBPM,
            rmssdMs: rmssd,
            sdnnMs: sdnn,
            pnn50Percent: pnn50,
            poincareSD1Ms: sd1,
            poincareSD2Ms: sd2,
            poincarePoints: poincare,
            rhythmRegularity: rhythm,
            unavailabilityReason: unavailReason
        )
    }

    private static func estimateFundamentalPeriodSec(bvp: [Double], fs: Double) -> Double {
        let n = min(bvp.count, Int(fs * 8.0))
        guard n >= Int(fs * 3.0) else { return 0.85 }
        let slice = Array(bvp.prefix(n))
        let m = slice.reduce(0, +) / Double(n)
        let c = slice.map { $0 - m }
        let minLag = max(4, Int(round(0.36 * fs)))
        let maxLag = min(Int(round(1.45 * fs)), n / 2)
        guard maxLag > minLag else { return 0.85 }
        var corrs = [Double](repeating: 0.0, count: maxLag + 1)
        var bestLag = minLag
        var bestR = -1.0
        for lag in minLag...maxLag {
            var num = 0.0, d1 = 0.0, d2 = 0.0
            let lim = n - lag
            for k in 0..<lim {
                let a = c[k], b = c[k + lag]
                num += a * b; d1 += a * a; d2 += b * b
            }
            let r = num / max(1e-12, sqrt(d1 * d2))
            corrs[lag] = r
            if r > bestR { bestR = r; bestLag = lag }
        }
        // Harmonic guard: if 2x lag (half BPM) has nearly equal autocorrelation, prefer the true fundamental
        let doubleLag = bestLag * 2
        if doubleLag <= maxLag && corrs[doubleLag] >= bestR * 0.86 && bestR > 0.25 {
            bestLag = doubleLag
        }
        return Double(bestLag) / fs
    }

    private static func emptyResult(reason: String) -> VariabilityResult {
        VariabilityResult(
            peakTimesSec: [], rawIBIMs: [], artifactFlags: [], cleanedIBIMs: [],
            artifactRatio: 1.0, meanBPM: nil, rmssdMs: nil, sdnnMs: nil, pnn50Percent: nil,
            poincareSD1Ms: nil, poincareSD2Ms: nil, poincarePoints: [],
            rhythmRegularity: .insufficientData, unavailabilityReason: reason
        )
    }
}
