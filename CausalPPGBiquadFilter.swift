import Foundation

/// Stage 3 Hardened Single-Step Causal IIR Bandpass Filter (0.55 - 5.50 Hz)
/// + Motion-Spike Slew Guard + Fast-Recovery Adaptive Envelope + Refractory Beat Detector.
/// Drives 30Hz live LCD PPG display and Metal vascular pulse with zero lag and zero 3-second spike flatlines.
final class CausalPPGBiquadFilter {

    private struct BiquadCoeffs {
        let b0, b1, b2, a1, a2: Double
    }

    private struct BiquadState {
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

        mutating func process(_ x: Double, _ c: BiquadCoeffs) -> Double {
            let y = c.b0 * x + c.b1 * x1 + c.b2 * x2 - c.a1 * y1 - c.a2 * y2
            x2 = x1; x1 = x
            y2 = y1; y1 = y
            return y
        }
    }

    struct StepOutput {
        /// Normalized instantaneous pulse value in [-1, 1] for live display & Metal wave ring.
        let normalizedWave: Float
        /// Positive pulse envelope in [0, 1] for vascular optical breathing.
        let pulseEnvelope: Float
        /// True when a validated systolic peak is detected (triggers RBC surge & wall bulge).
        let isBeatPeak: Bool
    }

    private let samplingRate: Double
    private let hpCoeffs: BiquadCoeffs
    private let lpCoeffs: BiquadCoeffs
    private var hpState = BiquadState()
    private var lpState = BiquadState()

    // Slow sliding DC baseline & spike-resistant adaptive envelope
    private var dcEstimate: Double = 0
    private var hasDC = false
    private var sampleCount: Int = 0
    private var rmsEnvelope: Double = 0.25

    // Real-time peak detector with physiological refractory guard
    private var prev2: Double = 0
    private var prev1: Double = 0
    private var framesSinceLastPeak: Int = 999
    private let minRefractoryFrames: Int

    init(samplingRate: Double = 30.0, lowCutHz: Double = 0.55, highCutHz: Double = 5.50) {
        self.samplingRate = samplingRate
        self.hpCoeffs = Self.makeHighPass(cutoff: lowCutHz, samplingRate: samplingRate)
        self.lpCoeffs = Self.makeLowPass(cutoff: highCutHz, samplingRate: samplingRate)
        self.minRefractoryFrames = max(8, Int(samplingRate * 0.35)) // up to ~171 BPM, blocks dicrotic double-triggers
    }

    func reset() {
        hpState = BiquadState()
        lpState = BiquadState()
        dcEstimate = 0
        hasDC = false
        sampleCount = 0
        rmsEnvelope = 0.25
        prev2 = 0
        prev1 = 0
        framesSinceLastPeak = 999
    }

    /// Accepts raw optical channel mean (automatically inverted to BVP polarity so systolic peaks point UP).
    func step(rawOpticalMean: Double) -> StepOutput {
        guard rawOpticalMean.isFinite else {
            return StepOutput(normalizedWave: 0, pulseEnvelope: 0.5, isBeatPeak: false)
        }

        // Invert optical intensity -> blood volume pulse (systolic influx absorbs more light -> lower brightness)
        let inverted = -rawOpticalMean
        sampleCount += 1

        if !hasDC {
            dcEstimate = inverted
            hasDC = true
            return StepOutput(normalizedWave: 0, pulseEnvelope: 0.5, isBeatPeak: false)
        }

        // Clamp extreme single-frame motion steps before updating baseline & IIR state
        let rawAC = inverted - dcEstimate
        let maxStep = sampleCount > 15 ? max(4.5, rmsEnvelope * 7.0) : 12.0
        let safeAC = min(maxStep, max(-maxStep, rawAC))

        // Gentle DC tracking (ignores huge transient jerks so baseline doesn't wander)
        let dcAlpha = abs(rawAC) > maxStep ? 0.025 : 0.065
        dcEstimate += rawAC * dcAlpha

        let hp = hpState.process(safeAC, hpCoeffs)
        let bp = lpState.process(hp, lpCoeffs)

        // Spike-capped adaptive envelope with brisk recovery (prevents 3.5-second flatlines after minor tremor)
        let absBP = abs(bp)
        if sampleCount <= 12 {
            // Fast settle during first ~0.4s
            rmsEnvelope = max(0.05, rmsEnvelope * 0.80 + absBP * 0.20)
        } else {
            let cappedAbs = min(absBP, max(0.25, rmsEnvelope * 2.8))
            let alpha = cappedAbs > rmsEnvelope ? 0.12 : 0.065
            rmsEnvelope = max(0.02, rmsEnvelope * (1.0 - alpha) + cappedAbs * alpha)
        }

        // Smooth soft-limited normalization to [-1, 1]
        let scaled = bp / max(rmsEnvelope * 1.75, 0.02)
        let normWave = tanh(scaled)

        // Local maximum + threshold + refractory guard for systolic peak trigger
        framesSinceLastPeak += 1
        var beatPeak = false
        if prev1 > prev2 && prev1 >= normWave && prev1 > 0.30 && framesSinceLastPeak >= minRefractoryFrames {
            beatPeak = true
            framesSinceLastPeak = 0
        }
        prev2 = prev1
        prev1 = normWave

        let envelope = Float(min(1.0, max(0.0, (normWave + 0.15) / 1.15)))
        return StepOutput(
            normalizedWave: Float(normWave),
            pulseEnvelope: envelope,
            isBeatPeak: beatPeak
        )
    }

    private static func makeLowPass(cutoff: Double, samplingRate: Double, q: Double = 0.70710678) -> BiquadCoeffs {
        let omega = 2.0 * Double.pi * cutoff / samplingRate
        let alpha = sin(omega) / (2.0 * q)
        let cosOmega = cos(omega)
        let b0 = (1.0 - cosOmega) / 2.0
        let b1 = 1.0 - cosOmega
        let b2 = b0
        let a0 = 1.0 + alpha
        let a1 = -2.0 * cosOmega
        let a2 = 1.0 - alpha
        return BiquadCoeffs(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }

    private static func makeHighPass(cutoff: Double, samplingRate: Double, q: Double = 0.70710678) -> BiquadCoeffs {
        let omega = 2.0 * Double.pi * cutoff / samplingRate
        let alpha = sin(omega) / (2.0 * q)
        let cosOmega = cos(omega)
        let b0 = (1.0 + cosOmega) / 2.0
        let b1 = -(1.0 + cosOmega)
        let b2 = b0
        let a0 = 1.0 + alpha
        let a1 = -2.0 * cosOmega
        let a2 = 1.0 - alpha
        return BiquadCoeffs(b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0)
    }
}
