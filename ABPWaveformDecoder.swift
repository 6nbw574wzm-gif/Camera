import Foundation
import CoreML

/// Decodes 100 Q0 ABP tokens into a 500-sample ABP waveform (Stage 3 direct-pointer optimized).
public final class ABPWaveformDecoder {

    private let decoder: ABPDecoder

    public init(
        configuration: MLModelConfiguration = MLModelConfiguration()
    ) throws {
        self.decoder = try ABPDecoder(configuration: configuration)
    }

    public func predict(
        codes: [Int32]
    ) throws -> (
        normalized: [Float],
        mmHg: [Float]
    ) {
        guard codes.count == 100 else {
            throw CardioPipelineError.invalidInput(
                "ABP decoder expects exactly 100 Q0 codes."
            )
        }

        let codebook = CardioLMWeights.q0Codebook
        guard codebook.count == 64 * 8 else {
            throw CardioPipelineError.invalidWeights
        }

        let latent = try MLMultiArray(shape: [1, 8, 100], dataType: .float32)
        let sC = latent.strides[1].intValue
        let sT = latent.strides[2].intValue
        let lPtr = latent.dataPointer.assumingMemoryBound(to: Float32.self)

        for t in 0..<100 {
            let code = Int(codes[t])
            guard (0..<64).contains(code) else {
                throw CardioPipelineError.invalidInput(
                    "ABP Q0 code at index \(t) is outside 0..<64."
                )
            }
            let cBase = code * 8
            for c in 0..<8 {
                lPtr[c * sC + t * sT] = codebook[cBase + c]
            }
        }

        let provider = try MLDictionaryFeatureProvider(dictionary: ["latent": latent])
        let output = try decoder.model.prediction(from: provider)

        guard let waveform = output
            .featureValue(for: "abp_normalized")?
            .multiArrayValue,
              waveform.shape.map(\.intValue) == [1, 500]
        else {
            throw CardioPipelineError.invalidModelOutput(
                "ABPDecoder.abp_normalized [1,500]"
            )
        }

        let normalized: [Float]
        if waveform.dataType == .float32 {
            let sLast = waveform.strides[1].intValue
            let wPtr = waveform.dataPointer.assumingMemoryBound(to: Float32.self)
            normalized = (0..<500).map { wPtr[$0 * sLast] }
        } else {
            normalized = (0..<500).map { waveform[$0].floatValue }
        }

        // contracts.py: denormalize_bp(x) = x * 50 + 100
        let mmHg = normalized.map { $0 * 50.0 + 100.0 }
        return (normalized, mmHg)
    }
}
