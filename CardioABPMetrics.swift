import Foundation

/// Signal-derived ABP summary values.
/// Computed from beat-wise median systolic peaks and diastolic troughs inside the
/// de-edged interior of the 125 Hz generated waveform to prevent boundary artifacts
/// from skewing estimates. Not a clinically validated cuff blood-pressure measurement.
public struct CardioABPMetrics: Equatable, Sendable {
    public let systolic: Double       // SBP: median interior systolic peak, mmHg
    public let diastolic: Double      // DBP: median interior diastolic trough, mmHg
    public let mean: Double           // MAP approximation: whole-cycle mean, mmHg
    public let pulsePressure: Double  // SBP - DBP, mmHg
    public let beatCount: Int         // Number of interior cycles used

    public init(waveformMMHg: [Float], sampleRateHz: Double = 125.0) throws {
        guard !waveformMMHg.isEmpty else {
            throw CardioABPMetricsError.emptyWaveform
        }
        guard waveformMMHg.allSatisfy({ $0.isFinite }) else {
            throw CardioABPMetricsError.nonFiniteSamples
        }

        let values = waveformMMHg.map(Double.init)
        let n = values.count

        // Trim ~0.32s boundary artifacts on both ends of a 500-sample (4s) generated window.
        let trimCount: Int
        if n >= 250 {
            trimCount = min(40, n / 8)
        } else if n >= 60 {
            trimCount = n / 10
        } else {
            trimCount = 0
        }

        let interior: [Double] = (n - 2 * trimCount >= 40)
            ? Array(values[trimCount..<(n - trimCount)])
            : values

        let sorted = interior.sorted()
        let p5  = sorted[Int(Double(sorted.count - 1) * 0.05)]
        let p10 = sorted[Int(Double(sorted.count - 1) * 0.10)]
        let p90 = sorted[Int(Double(sorted.count - 1) * 0.90)]
        let p95 = sorted[Int(Double(sorted.count - 1) * 0.95)]

        let peakThreshold = p10 + (p90 - p10) * 0.60
        let minPeakGap = max(8, Int((sampleRateHz * 0.336).rounded())) // up to ~178 BPM

        var peaks: [Int] = []
        if interior.count >= 3 {
            for i in 1..<(interior.count - 1) {
                let v = interior[i]
                guard v >= peakThreshold && v >= interior[i - 1] && v > interior[i + 1] else { continue }
                if let last = peaks.last, (i - last) < minPeakGap {
                    if v > interior[last] {
                        peaks[peaks.count - 1] = i
                    }
                } else {
                    peaks.append(i)
                }
            }
        }

        var troughs: [Int] = []
        if peaks.count >= 2 {
            for pair in zip(peaks, peaks.dropFirst()) {
                if let tIdx = (pair.0...pair.1).min(by: { interior[$0] < interior[$1] }) {
                    troughs.append(tIdx)
                }
            }
            let edgeLeadMin = max(12, Int(sampleRateHz * 0.14))
            if peaks[0] >= edgeLeadMin,
               let t0 = (0..<peaks[0]).min(by: { interior[$0] < interior[$1] }),
               t0 > 2 {
                troughs.insert(t0, at: 0)
            }
            if interior.count - 1 - peaks[peaks.count - 1] >= edgeLeadMin,
               let tLast = (peaks[peaks.count - 1]..<interior.count).min(by: { interior[$0] < interior[$1] }),
               tLast < interior.count - 3 {
                troughs.append(tLast)
            }
        }

        var systolicValue: Double
        var diastolicValue: Double
        var meanValue: Double
        let usedBeats: Int

        if peaks.count >= 2 && troughs.count >= 2 {
            systolicValue = Self.median(peaks.map { interior[$0] })
            diastolicValue = Self.median(troughs.map { interior[$0] })
            let cycleStart = troughs[0]
            let cycleEnd = troughs[troughs.count - 1]
            if cycleEnd - cycleStart >= 20 {
                let slice = interior[cycleStart...cycleEnd]
                meanValue = slice.reduce(0, +) / Double(slice.count)
            } else {
                meanValue = interior.reduce(0, +) / Double(interior.count)
            }
            usedBeats = peaks.count
        } else if !peaks.isEmpty && !troughs.isEmpty {
            systolicValue = Self.median(peaks.map { interior[$0] })
            diastolicValue = Self.median(troughs.map { interior[$0] })
            meanValue = interior.reduce(0, +) / Double(interior.count)
            usedBeats = peaks.count
        } else {
            systolicValue = p95
            diastolicValue = p5
            meanValue = interior.reduce(0, +) / Double(interior.count)
            usedBeats = 0
        }

        if systolicValue <= diastolicValue {
            systolicValue = interior.max() ?? p95
            diastolicValue = interior.min() ?? p5
        }

        guard systolicValue > diastolicValue else {
            throw CardioABPMetricsError.invalidWaveform
        }

        self.systolic = systolicValue
        self.diastolic = diastolicValue
        self.mean = meanValue
        self.pulsePressure = systolicValue - diastolicValue
        self.beatCount = usedBeats
    }

    public var systolicText: String { systolic.formatted(.number.precision(.fractionLength(0))) }
    public var diastolicText: String { diastolic.formatted(.number.precision(.fractionLength(0))) }
    public var meanText: String { mean.formatted(.number.precision(.fractionLength(0))) }
    public var pulsePressureText: String { pulsePressure.formatted(.number.precision(.fractionLength(0))) }

    private static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let s = values.sorted()
        let mid = s.count / 2
        return s.count % 2 == 0 ? (s[mid - 1] + s[mid]) * 0.5 : s[mid]
    }
}

public enum CardioABPMetricsError: Error {
    case emptyWaveform
    case nonFiniteSamples
    case invalidWaveform
}
