import Foundation

/// Phase 5.3.1 无损形态预处理与独立 MQI 质量评估管线：
/// 1. 极性取反（-x）+ 窗内去均值，彻底取消 0.5–12.0 Hz 零初始态 Biquad 滤波（消除 6 秒短窗边界振铃，
///    与真机三连复测极差 0.54 岁的无滤波交切线足点对齐链路 1:1 对齐）
/// 2. Catmull-Rom 三次样条 + 交切线收缩足点对齐（Intersecting-Tangent Foot Alignment）
/// 3. Catmull-Rom 100 点重采样（不做逐拍独立 Z-score、不做单拍首尾线性去斜）
/// 4. 单拍相关性 + MAD 异常拍剔除 -> 中位模板合成 -> 末尾统一执行单次 Z-score: (x - mean) / (std + 1e-8)
/// 5. 独立 MQI 门控：区分「重按压扁 (isOverPressed)」与「弱振幅量化底噪 (isWeakAmplitude)」，与心率 NSQI 解耦
final class PPGMorphologyPreprocessor: Sendable {

    private let samplingRate: Double
    private let targetLength: Int = 100

    init(samplingRate: Double = 30.0) {
        self.samplingRate = samplingRate
    }

    struct MorphologyQuality: Sendable, Equatable {
        let mqiScore: Double            // 0..1 形态综合质量分
        let meanBeatCorrelation: Double // 干净心搏与中位模板的平均相关系数
        let peakIndex: Int              // 收缩主峰在 0..99 中的索引位置
        let top80Width: Int             // >= 0.8 * peak 的峰顶平台点数（重按压扁时会显著增宽）
        let redDC: Double               // 窗口原始光强均值（用于饱和检测）
        let acPeakToPeak: Double        // 窗口原始光强 p95 - p5 交流幅值（灰度级）
        let perfusionIndexPct: Double   // 窗口灌注指数 AC(p95-p5)/DC (%)
        let isOverPressed: Bool         // 是否判定为手指按压过重导致波形压扁/饱和
        let isWeakAmplitude: Bool       // 是否判定为热舒张/弱灌注导致的低振幅量化底噪窗口
    }

    struct TemplateResult: Sendable {
        let normalizedTemplate: [Float] // 长度严格为 100，已完成单次最终 Z-score
        let beatsUsed: Int
        let totalCandidateBeats: Int
        let quality: MorphologyQuality
    }

    /// 从 5~6 秒（150~180 帧）硬件锁定后的原始光强切片中构建 100 点足点对齐中位模板与 MQI 质量诊断
    func buildNormalizedTemplate(rawOpticalWindow: [Double], referenceBPM: Double?) -> TemplateResult? {
        guard rawOpticalWindow.count >= 105 else { return nil }

        let sanitizedRaw = rawOpticalWindow.map { $0.isFinite ? $0 : 0.0 }
        let dc = sanitizedRaw.reduce(0, +) / Double(sanitizedRaw.count)
        guard dc > 1.0 else { return nil }

        let sortedRaw = sanitizedRaw.sorted()
        let p5 = sortedRaw[max(0, Int(Double(sortedRaw.count - 1) * 0.05))]
        let p95 = sortedRaw[min(sortedRaw.count - 1, Int(Double(sortedRaw.count - 1) * 0.95))]
        let acPtp = max(0.0, p95 - p5)
        let piPct = (acPtp / max(dc, 1e-6)) * 100.0

        // 1. 极性取反 + 去均值（无 Biquad 滤波，100% 保留原始收缩肩部与舒张回落形态）
        let inverted = sanitizedRaw.map { -$0 }
        let invMean = inverted.reduce(0, +) / Double(inverted.count)
        let bvp = inverted.map { $0 - invMean }
        guard bvp.count >= 90 else { return nil }

        let expectedPeriod: Double = {
            if let bpm = referenceBPM, bpm >= 42.0 && bpm <= 190.0 {
                return samplingRate * 60.0 / bpm
            }
            return samplingRate * 0.85
        }()

        // 2. 收缩主峰检测 -> Catmull-Rom 交切线法精准定位每一拍的分数帧收缩足点（Foot）
        let peaks = detectSystolicPeaks(in: bvp, expectedPeriod: expectedPeriod)
        guard peaks.count >= 3 else { return nil }

        let feet = detectIntersectingTangentFeet(in: bvp, peaks: peaks, expectedPeriod: expectedPeriod)
        guard feet.count >= 3 else { return nil }

        // 3. 逐拍提取：Catmull-Rom 100 点重采样（不做逐拍 Z-score 与首尾线性去斜）
        let minLen = expectedPeriod * 0.65
        let maxLen = expectedPeriod * 1.40
        var candidateBeats: [[Double]] = []
        candidateBeats.reserveCapacity(feet.count - 1)

        for i in 0..<(feet.count - 1) {
            let t0 = feet[i]
            let t1 = feet[i + 1]
            let cycleLen = t1 - t0
            guard cycleLen >= minLen && cycleLen <= maxLen else { continue }

            var beat = [Double](repeating: 0.0, count: targetLength)
            for j in 0..<targetLength {
                let frac = Double(j) / Double(targetLength - 1)
                let t = t0 + cycleLen * frac
                beat[j] = catmullRomEval(bvp, at: t).value
            }

            guard let std = standardDeviation(beat), std > 1e-6 else { continue }

            // 形态初检：确保收缩主峰落在前 55% 区间内，剔除倒置或伪影脏拍
            if let maxIdx = beat.indices.max(by: { beat[$0] < beat[$1] }) {
                guard maxIdx >= 8 && maxIdx <= 55 else { continue }
            }

            candidateBeats.append(beat)
        }

        guard candidateBeats.count >= 2 else { return nil }

        // 4. 单拍 MAD + 相关性异常拍剔除（剔除偶发抖动畸形拍后再合成中位模板）
        let initialMedian = elementwiseMedian(candidateBeats)
        guard let initZ = zScoreDouble(initialMedian) else { return nil }

        var correlations: [Double] = []
        correlations.reserveCapacity(candidateBeats.count)
        for beat in candidateBeats {
            if let bz = zScoreDouble(beat) {
                var dot = 0.0
                for j in 0..<targetLength { dot += bz[j] * initZ[j] }
                correlations.append(dot / Double(targetLength))
            } else {
                correlations.append(0.0)
            }
        }

        let medCorr = median(correlations)
        let madCorr = median(correlations.map { abs($0 - medCorr) })
        let corrFloor = max(0.80, medCorr - max(0.08, 3.0 * 1.4826 * madCorr))

        var cleanBeats: [[Double]] = []
        var cleanCorrs: [Double] = []
        for idx in candidateBeats.indices {
            if correlations[idx] >= corrFloor {
                cleanBeats.append(candidateBeats[idx])
                cleanCorrs.append(correlations[idx])
            }
        }
        if cleanBeats.count < 2 {
            cleanBeats = candidateBeats
            cleanCorrs = correlations
        }

        // 5. 干净心搏逐点取中位数 -> 统一执行单次最终 Z-score: (x - mean) / (std + 1e-8)
        let template = elementwiseMedian(cleanBeats)
        let mean = template.reduce(0, +) / Double(targetLength)
        let variance = template.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(targetLength)
        let std = sqrt(max(variance, 0.0))
        guard std > 1e-6 else { return nil }

        let finalDouble = template.map { ($0 - mean) / (std + 1e-8) }
        let finalFloat = finalDouble.map { Float($0) }

        // 6. 独立形态质量、重按检测与弱振幅量化底噪门控（MQI）
        let peakIdx = finalDouble.indices.max(by: { finalDouble[$0] < finalDouble[$1] }) ?? 0
        let peakVal = finalDouble[peakIdx]
        let top80Threshold = 0.80 * peakVal
        var top80Width = 0
        for v in finalDouble where v >= top80Threshold {
            top80Width += 1
        }

        let meanCorr = cleanCorrs.isEmpty ? 0.0 : cleanCorrs.reduce(0, +) / Double(cleanCorrs.count)

        // 重按判据：收缩峰顶宽平台 / 峰位严重拖后 / 红通道饱和 / 极低灌注阻断
        let isOverPressed = (top80Width >= 24) || (peakIdx >= 34) || (dc >= 248.0) || (piPct < 0.45)

        // 弱振幅量化底噪判据（例如长测后段热舒张导致振幅衰减至 <1.7 灰度级且 PI <0.90%）
        let isWeakAmplitude = (piPct < 0.90) && (acPtp < 1.70)

        let widthScore = clamp01((28.0 - Double(top80Width)) / 12.0)
        let peakScore = clamp01((36.0 - Double(peakIdx)) / 14.0)
        let piScore = clamp01((piPct - 0.35) / 1.65)
        let mqiScore = clamp01(0.40 * clamp01(meanCorr) + 0.30 * widthScore + 0.15 * peakScore + 0.15 * piScore)

        let quality = MorphologyQuality(
            mqiScore: mqiScore,
            meanBeatCorrelation: meanCorr,
            peakIndex: peakIdx,
            top80Width: top80Width,
            redDC: dc,
            acPeakToPeak: acPtp,
            perfusionIndexPct: piPct,
            isOverPressed: isOverPressed,
            isWeakAmplitude: isWeakAmplitude
        )

        return TemplateResult(
            normalizedTemplate: finalFloat,
            beatsUsed: cleanBeats.count,
            totalCandidateBeats: candidateBeats.count,
            quality: quality
        )
    }

    // MARK: - Peak & Intersecting-Tangent Foot Detection

    private func detectSystolicPeaks(in signal: [Double], expectedPeriod: Double) -> [Int] {
        let minDist = max(10, Int(expectedPeriod * 0.62))
        let localRad = max(2, Int(expectedPeriod * 0.22))
        let leftPromRad = max(4, Int(expectedPeriod * 0.42))
        let rightPromRad = max(6, Int(expectedPeriod * 0.65))
        guard signal.count > localRad * 2 else { return [] }

        let std = standardDeviation(signal) ?? 0.0
        let promThresh = max(0.35 * std, 1e-4)

        var peaks: [Int] = []
        for i in localRad..<(signal.count - localRad) {
            let v = signal[i]
            let localMax = signal[(i - localRad)...(i + localRad)].max() ?? v
            guard v >= localMax else { continue }

            let lStart = max(0, i - leftPromRad)
            let rEnd = min(signal.count - 1, i + rightPromRad)
            let leftMin = signal[lStart...i].min() ?? v
            let rightMin = signal[i...rEnd].min() ?? v
            let prominence = v - max(leftMin, rightMin)
            guard prominence >= promThresh else { continue }

            if let prev = peaks.last, i - prev < minDist {
                if v > signal[prev] {
                    peaks.removeLast()
                    peaks.append(i)
                }
                continue
            }
            peaks.append(i)
        }
        return peaks
    }

    /// 交切线收缩足点定位：在连续 Catmull-Rom 曲线上寻找最大上升斜率切线与舒张最低水平线的交点
    private func detectIntersectingTangentFeet(
        in signal: [Double],
        peaks: [Int],
        expectedPeriod: Double
    ) -> [Double] {
        let lookback = max(6.0, expectedPeriod * 0.38)
        let steps = 120
        var feet: [Double] = []
        feet.reserveCapacity(peaks.count)

        for p in peaks {
            let sStart = max(0.0, Double(p) - lookback)
            let sEnd = Double(p)
            guard sEnd > sStart + 1.0 else { continue }

            var ts = [Double](repeating: 0.0, count: steps + 1)
            var vals = [Double](repeating: 0.0, count: steps + 1)
            var slopes = [Double](repeating: 0.0, count: steps + 1)

            var minVal = Double.infinity
            var minK = 0

            for k in 0...steps {
                let t = sStart + (sEnd - sStart) * (Double(k) / Double(steps))
                let res = catmullRomEval(signal, at: t)
                ts[k] = t
                vals[k] = res.value
                slopes[k] = res.derivative
                if res.value < minVal {
                    minVal = res.value
                    minK = k
                }
            }

            let searchFrom = (minK < steps - 4) ? minK : 0
            var steepK = searchFrom
            var maxSlope = -Double.infinity
            for k in searchFrom...steps {
                if slopes[k] > maxSlope {
                    maxSlope = slopes[k]
                    steepK = k
                }
            }

            let tFoot: Double
            if maxSlope > 1e-6 {
                let rawFoot = ts[steepK] - (vals[steepK] - minVal) / maxSlope
                tFoot = max(sStart, min(Double(p) - 1.0, rawFoot))
            } else {
                tFoot = ts[minK]
            }
            feet.append(tFoot)
        }
        return feet
    }

    /// Catmull-Rom 三次样条求值与解析一阶导数
    private func catmullRomEval(_ y: [Double], at t: Double) -> (value: Double, derivative: Double) {
        let n = y.count
        guard n >= 2 else { return (y.first ?? 0.0, 0.0) }
        let clamped = max(0.0, min(Double(n - 1), t))
        let i1 = Int(floor(clamped))
        if i1 >= n - 1 {
            return (y[n - 1], y[n - 1] - y[n - 2])
        }

        let u = clamped - Double(i1)
        let i0 = max(0, i1 - 1)
        let i2 = min(n - 1, i1 + 1)
        let i3 = min(n - 1, i1 + 2)

        let p0 = y[i0], p1 = y[i1], p2 = y[i2], p3 = y[i3]
        let u2 = u * u
        let u3 = u2 * u

        let c1 = -p0 + p2
        let c2 = 2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3
        let c3 = -p0 + 3.0 * p1 - 3.0 * p2 + p3

        let value = 0.5 * ((2.0 * p1) + c1 * u + c2 * u2 + c3 * u3)
        let derivative = 0.5 * (c1 + 2.0 * c2 * u + 3.0 * c3 * u2)
        return (value, derivative)
    }

    // MARK: - Math Helpers

    private func elementwiseMedian(_ rows: [[Double]]) -> [Double] {
        var out = [Double](repeating: 0.0, count: targetLength)
        var col = [Double](repeating: 0.0, count: rows.count)
        for j in 0..<targetLength {
            for r in 0..<rows.count {
                col[r] = rows[r][j]
            }
            out[j] = median(col)
        }
        return out
    }

    private func standardDeviation(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let m = v.reduce(0, +) / Double(v.count)
        let variance = v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count)
        return sqrt(max(variance, 0.0))
    }

    private func zScoreDouble(_ input: [Double]) -> [Double]? {
        guard !input.isEmpty else { return nil }
        let m = input.reduce(0, +) / Double(input.count)
        let v = input.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(input.count)
        let sd = sqrt(max(v, 0.0))
        guard sd > 1e-6 else { return nil }
        return input.map { ($0 - m) / (sd + 1e-8) }
    }

    private func median(_ v: [Double]) -> Double {
        guard !v.isEmpty else { return 0 }
        let s = v.sorted()
        return s.count % 2 == 0 ? (s[s.count / 2 - 1] + s[s.count / 2]) * 0.5 : s[s.count / 2]
    }

    private func clamp01(_ x: Double) -> Double {
        min(1.0, max(0.0, x))
    }
}
