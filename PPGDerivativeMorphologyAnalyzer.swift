import Foundation

/// Phase 7B 独立 VPG / APG 形态求导管线（与 CoreML 无损足点模板完全分叉，互不干扰）
/// - 仅在动态选出的最优质量窗口内提取谷-谷中位心拍模板，采用 9 点 Savitzky-Golay 平滑求导
/// - 显式声明 supportedSites = ["fingertip"]
enum PPGDerivativeMorphologyAnalyzer {

    static let supportedSites: [String] = ["fingertip"]

    struct DerivativeMorphologyResult: Codable, Sendable {
        let supportedSites: [String]
        let beatsUsed: Int
        let medianBeat100: [Double]
        let vpg100: [Double]
        let apg100: [Double]
        let aIndex: Int?
        let bIndex: Int?
        let cIndex: Int?
        let dIndex: Int?
        let eIndex: Int?
        let bOverA: Double?
        let dOverA: Double?
        let agingIndex: Double?       // (b - c - d - e) / a
        let riseTimeMs: Double?
        let pulseWidth50Ms: Double?
        let isAvailable: Bool
        let unavailabilityReason: String?

        enum CodingKeys: String, CodingKey {
            case supportedSites = "supported_sites"
            case beatsUsed = "beats_used"
            case medianBeat100 = "median_beat_100"
            case vpg100 = "vpg_100"
            case apg100 = "apg_100"
            case aIndex = "a_index"
            case bIndex = "b_index"
            case cIndex = "c_index"
            case dIndex = "d_index"
            case eIndex = "e_index"
            case bOverA = "b_over_a"
            case dOverA = "d_over_a"
            case agingIndex = "aging_index"
            case riseTimeMs = "rise_time_ms"
            case pulseWidth50Ms = "pulse_width_50_ms"
            case isAvailable = "is_available"
            case unavailabilityReason = "unavailability_reason"
        }
    }

    static func analyze(
        signal: PPGSignalResampler.UniformSignal,
        optimalWindow: PPGSignalResampler.QualityWindowResult,
        peakTimesSec: [Double],
        measurementSite: String = "fingertip"
    ) -> DerivativeMorphologyResult {
        guard supportedSites.contains(measurementSite) else {
            return unavailable(reason: "unsupported_measurement_site")
        }

        let fs = signal.sampleRateHz
        let bvp = signal.filteredBVP

        // 选取落在最优质量窗口内的峰（若不足则放宽至全段）
        var winPeaks = peakTimesSec.filter { $0 >= optimalWindow.startSec && $0 <= optimalWindow.endSec }
        if winPeaks.count < 4 {
            winPeaks = peakTimesSec
        }
        guard winPeaks.count >= 4 else {
            return unavailable(reason: "insufficient_beats_in_window")
        }

        // 寻找相邻收缩峰之间的谷点（trough-to-trough 单拍切片）
        var troughs: [Int] = []
        for k in 0..<(winPeaks.count - 1) {
            let i0 = max(0, min(bvp.count - 1, Int(round(winPeaks[k] * fs))))
            let i1 = max(0, min(bvp.count - 1, Int(round(winPeaks[k + 1] * fs))))
            guard i1 > i0 + 5 else { continue }
            var minVal = bvp[i0]
            var minIdx = i0
            for j in i0...i1 {
                if bvp[j] < minVal {
                    minVal = bvp[j]
                    minIdx = j
                }
            }
            troughs.append(minIdx)
        }

        var normalizedBeats: [[Double]] = []
        var beatDurationsSec: [Double] = []
        for k in 0..<max(0, troughs.count - 1) {
            let s0 = troughs[k]
            let s1 = troughs[k + 1]
            let len = s1 - s0
            guard len >= 20 && len <= 95 else { continue }
            let seg = Array(bvp[s0..<s1])
            guard let minV = seg.min(), let maxV = seg.max(), (maxV - minV) > 1e-6 else { continue }
            let norm = seg.map { ($0 - seg[0]) / (maxV - minV) }
            let resampled = resampleLinear(norm, targetCount: 100)
            normalizedBeats.append(resampled)
            beatDurationsSec.append(Double(len) / fs)
        }

        guard normalizedBeats.count >= 3 else {
            return unavailable(reason: "insufficient_valid_trough_beats")
        }

        // 逐点中位合成 100 点单拍模板
        var medianBeat = [Double](repeating: 0, count: 100)
        for i in 0..<100 {
            let col = normalizedBeats.map { $0[i] }.sorted()
            medianBeat[i] = col[col.count / 2]
        }

        // 9 点 Savitzky-Golay 平滑 + 一阶 VPG + 二阶 APG
        let (_, vpg, apg) = savgol9PointDerivatives(medianBeat, dt: 1.0 / 100.0)

        // 定位 APG a-b-c-d-e 拐点
        let aIdx = argMax(apg, from: 2, to: 25)
        let bIdx = argMin(apg, from: min(98, aIdx + 2), to: min(45, aIdx + 22))
        let cIdx = argMax(apg, from: min(98, bIdx + 2), to: min(62, bIdx + 22))
        let dIdx = argMin(apg, from: min(98, cIdx + 2), to: min(76, cIdx + 20))
        let eIdx = argMax(apg, from: min(98, dIdx + 2), to: min(88, dIdx + 20))

        let aVal = apg[aIdx]
        let bOverA: Double? = abs(aVal) > 1e-9 ? (apg[bIdx] / aVal) : nil
        let dOverA: Double? = abs(aVal) > 1e-9 ? (apg[dIdx] / aVal) : nil
        let agingIdx: Double? = abs(aVal) > 1e-9 ? ((apg[bIdx] - apg[cIdx] - apg[dIdx] - apg[eIdx]) / aVal) : nil

        // 上升时间与 PW50（按中位拍长换算 ms）
        let sortedDur = beatDurationsSec.sorted()
        let medBeatDurMs = sortedDur[sortedDur.count / 2] * 1000.0
        let sysPeakIdx = argMax(medianBeat, from: 5, to: 55)
        let riseTimeMs = (Double(sysPeakIdx) / 100.0) * medBeatDurMs
        let halfHeight = 0.5 * (medianBeat[sysPeakIdx] + medianBeat[0])
        let aboveHalfCount = medianBeat.filter { $0 >= halfHeight }.count
        let pw50Ms = (Double(aboveHalfCount) / 100.0) * medBeatDurMs

        return DerivativeMorphologyResult(
            supportedSites: supportedSites,
            beatsUsed: normalizedBeats.count,
            medianBeat100: medianBeat,
            vpg100: vpg,
            apg100: apg,
            aIndex: aIdx,
            bIndex: bIdx,
            cIndex: cIdx,
            dIndex: dIdx,
            eIndex: eIdx,
            bOverA: bOverA,
            dOverA: dOverA,
            agingIndex: agingIdx,
            riseTimeMs: riseTimeMs,
            pulseWidth50Ms: pw50Ms,
            isAvailable: true,
            unavailabilityReason: nil
        )
    }

    // MARK: - Helpers

    private static func resampleLinear(_ src: [Double], targetCount: Int) -> [Double] {
        guard src.count >= 2, targetCount >= 2 else { return Array(repeating: 0, count: targetCount) }
        var out = [Double](repeating: 0, count: targetCount)
        let scale = Double(src.count - 1) / Double(targetCount - 1)
        for i in 0..<targetCount {
            let pos = Double(i) * scale
            let lo = Int(floor(pos))
            let hi = min(src.count - 1, lo + 1)
            let frac = pos - Double(lo)
            out[i] = src[lo] + frac * (src[hi] - src[lo])
        }
        return out
    }

    private static func savgol9PointDerivatives(_ y: [Double], dt: Double) -> ([Double], [Double], [Double]) {
        let n = y.count
        let kS:  [Double] = [-21, 14, 39, 54, 59, 54, 39, 14, -21].map { $0 / 231.0 }
        let kD1: [Double] = [-4, -3, -2, -1, 0, 1, 2, 3, 4].map { $0 / (60.0 * dt) }
        let kD2: [Double] = [28, 7, -8, -17, -20, -17, -8, 7, 28].map { $0 / (462.0 * dt * dt) }

        var smooth = [Double](repeating: 0, count: n)
        var d1 = [Double](repeating: 0, count: n)
        var d2 = [Double](repeating: 0, count: n)
        for i in 0..<n {
            var sVal = 0.0, d1Val = 0.0, d2Val = 0.0
            for k in -4...4 {
                let idx = max(0, min(n - 1, i + k))
                let v = y[idx]
                sVal  += v * kS[k + 4]
                d1Val += v * kD1[k + 4]
                d2Val += v * kD2[k + 4]
            }
            smooth[i] = sVal
            d1[i] = d1Val
            d2[i] = d2Val
        }
        return (smooth, d1, d2)
    }

    private static func argMax(_ a: [Double], from: Int, to: Int) -> Int {
        let lo = max(0, min(a.count - 1, from))
        let hi = max(lo, min(a.count - 1, to))
        var best = lo
        for i in lo...hi where a[i] > a[best] { best = i }
        return best
    }

    private static func argMin(_ a: [Double], from: Int, to: Int) -> Int {
        let lo = max(0, min(a.count - 1, from))
        let hi = max(lo, min(a.count - 1, to))
        var best = lo
        for i in lo...hi where a[i] < a[best] { best = i }
        return best
    }

    private static func unavailable(reason: String) -> DerivativeMorphologyResult {
        DerivativeMorphologyResult(
            supportedSites: supportedSites, beatsUsed: 0,
            medianBeat100: [], vpg100: [], apg100: [],
            aIndex: nil, bIndex: nil, cIndex: nil, dIndex: nil, eIndex: nil,
            bOverA: nil, dOverA: nil, agingIndex: nil, riseTimeMs: nil, pulseWidth50Ms: nil,
            isAvailable: false, unavailabilityReason: reason
        )
    }
}
