import Foundation
import CoreML

/// Stage 3 Optimized OmniCardio PPG -> ECG / ABP Inference Pipeline.
/// - Pre-allocates autoregressive buffers ONCE per modality branch and writes via stride-safe
///   direct pointers (eliminates ~19.5M NSNumber heap allocations per scan).
/// - Strictly preserves exact numerical parity with `PPGEncoderLatent`, `CardioLM_Transformer`,
///   `CardioLM_Transformer_ABP`, `ECGDecoder`, and `ABPDecoder`.
public final class OmniCardioPipeline {

    private let encoder: PPGEncoderLatent
    private let transformer: CardioLM_Transformer
    private let abpTransformer: CardioLM_Transformer_ABP
    private let decoder: ECGDecoder
    private let abpDecoder: ABPWaveformDecoder

    private let conditionLength = 106
    private let maxSequenceLength = 208
    private let predictionLength = 100
    private let hiddenSize = 512
    private let targetOffset: Float = 0.0

    public init(configuration: MLModelConfiguration = MLModelConfiguration()) throws {
        try CardioLMWeights.validate()
        encoder        = try PPGEncoderLatent(configuration: configuration)
        transformer    = try CardioLM_Transformer(configuration: configuration)
        abpTransformer = try CardioLM_Transformer_ABP(configuration: configuration)
        decoder        = try ECGDecoder(configuration: configuration)
        abpDecoder     = try ABPWaveformDecoder(configuration: configuration)
    }

    // MARK: - Joint Shared-Encoder Pipeline

    public func predictBoth(
        ppg: [Float],
        taskID: Int32 = 2
    ) throws -> (ecg: CardioPipelineResult, abp: CardioABPResult) {
        let ppgCodes = try encodeAndQuantizePPG(ppg, taskID: taskID)

        let ecgCodes = try autoregress(
            ppgCodes: ppgCodes,
            taskID: taskID,
            targetModality: 2,
            transformerModel: transformer.model
        )
        let ecgWave = try runDecoder(codes: ecgCodes)
        let ecgResult = CardioPipelineResult(ecg: ecgWave, generatedCodes: ecgCodes)

        let abpCodes = try autoregress(
            ppgCodes: ppgCodes,
            taskID: taskID,
            targetModality: 1,
            transformerModel: abpTransformer.model
        )
        let decodedABP = try abpDecoder.predict(codes: abpCodes)
        let abpResult = CardioABPResult(
            normalizedABP: decodedABP.normalized,
            abpMMHg: decodedABP.mmHg,
            generatedCodes: abpCodes
        )

        return (ecgResult, abpResult)
    }

    // MARK: - Single-Branch Pipelines

    public func predict(ppg: [Float], taskID: Int32 = 2) throws -> CardioPipelineResult {
        let ppgCodes = try encodeAndQuantizePPG(ppg, taskID: taskID)
        let generated = try autoregress(
            ppgCodes: ppgCodes,
            taskID: taskID,
            targetModality: 2,
            transformerModel: transformer.model
        )
        let ecg = try runDecoder(codes: generated)
        return CardioPipelineResult(ecg: ecg, generatedCodes: generated)
    }

    public func predictABP(ppg: [Float], taskID: Int32 = 2) throws -> CardioABPResult {
        let ppgCodes = try encodeAndQuantizePPG(ppg, taskID: taskID)
        let generated = try autoregress(
            ppgCodes: ppgCodes,
            taskID: taskID,
            targetModality: 1,
            transformerModel: abpTransformer.model
        )
        let decoded = try abpDecoder.predict(codes: generated)
        return CardioABPResult(
            normalizedABP: decoded.normalized,
            abpMMHg: decoded.mmHg,
            generatedCodes: generated
        )
    }

    // MARK: - Shared PPG Encode + Quantize

    private func encodeAndQuantizePPG(_ ppg: [Float], taskID: Int32) throws -> [Int32] {
        guard ppg.count == 500 else {
            throw CardioPipelineError.invalidInput("Expected exactly 500 PPG samples; got \(ppg.count).")
        }
        guard taskID == 2 else {
            throw CardioPipelineError.invalidInput("PPG translation requires Task.TRANSLATE (taskID: 2).")
        }
        let latent = try runEncoder(ppg)
        let ppgCodes = quantizeQ0(latent)
        guard ppgCodes.count == 100 else {
            throw CardioPipelineError.invalidModelOutput("PPG encoder/quantizer code count")
        }
        return ppgCodes
    }

    // MARK: - Encoder (Stride-Safe Direct Pointer Access)

    private func runEncoder(_ ppg: [Float]) throws -> [Float] {
        let input = try MLMultiArray(shape: [1, 1, 500], dataType: .float32)
        let inStride = input.strides[2].intValue
        let inPtr = input.dataPointer.assumingMemoryBound(to: Float32.self)
        if inStride == 1 {
            ppg.withUnsafeBufferPointer { src in
                if let base = src.baseAddress {
                    inPtr.update(from: base, count: 500)
                }
            }
        } else {
            for i in 0..<500 { inPtr[i * inStride] = ppg[i] }
        }

        let provider = try MLDictionaryFeatureProvider(dictionary: ["waveform": input])
        let output = try encoder.model.prediction(from: provider)

        guard let latent = output.featureValue(for: "latent")?.multiArrayValue,
              latent.shape.map(\.intValue) == [1, 8, 100] else {
            throw CardioPipelineError.invalidModelOutput("PPGEncoderLatent.latent [1,8,100]")
        }

        var timeMajor = [Float](repeating: 0, count: 100 * 8)
        let sC = latent.strides[1].intValue
        let sT = latent.strides[2].intValue
        if latent.dataType == .float32 {
            let lPtr = latent.dataPointer.assumingMemoryBound(to: Float32.self)
            for t in 0..<100 {
                let rowBase = t * 8
                for c in 0..<8 {
                    timeMajor[rowBase + c] = lPtr[c * sC + t * sT]
                }
            }
        } else {
            for t in 0..<100 {
                for c in 0..<8 {
                    timeMajor[t * 8 + c] = latent[c * 100 + t].floatValue
                }
            }
        }
        return timeMajor
    }

    // MARK: - Q0 Quantization

    private func quantizeQ0(_ latent: [Float]) -> [Int32] {
        let book = CardioLMWeights.q0Codebook
        var result = [Int32](repeating: 0, count: 100)

        latent.withUnsafeBufferPointer { lBuf in
            book.withUnsafeBufferPointer { bBuf in
                guard let lPtr = lBuf.baseAddress, let bPtr = bBuf.baseAddress else { return }
                for t in 0..<100 {
                    let tOff = t * 8
                    var bestIndex = 0
                    var bestDistance = Float.greatestFiniteMagnitude
                    for k in 0..<64 {
                        let kOff = k * 8
                        var distance: Float = 0
                        for c in 0..<8 {
                            let delta = lPtr[tOff + c] - bPtr[kOff + c]
                            distance += delta * delta
                        }
                        if distance < bestDistance {
                            bestDistance = distance
                            bestIndex = k
                        }
                    }
                    result[t] = Int32(bestIndex)
                }
            }
        }
        return result
    }

    // MARK: - Zero-Churn Pre-Allocated Autoregressive Generation

    private func autoregress(
        ppgCodes: [Int32],
        taskID: Int32,
        targetModality: Int32,
        transformerModel: MLModel
    ) throws -> [Int32] {
        guard ppgCodes.count == 100 else {
            throw CardioPipelineError.invalidInput("Expected 100 PPG codes.")
        }
        guard taskID == 2 else {
            throw CardioPipelineError.invalidInput("Autoregressive translation requires taskID 2.")
        }

        // Pre-allocate all 4 input MLMultiArrays ONCE for the entire 100-step loop!
        let maxSeq = maxSequenceLength
        let hidden = hiddenSize
        let tokens     = try MLMultiArray(shape: [1, NSNumber(value: maxSeq), NSNumber(value: hidden)], dataType: .float32)
        let allowed    = try MLMultiArray(shape: [1, 1, NSNumber(value: maxSeq), NSNumber(value: maxSeq)], dataType: .float32)
        let positions  = try MLMultiArray(shape: [1, NSNumber(value: maxSeq)], dataType: .float32)
        let modalities = try MLMultiArray(shape: [1, NSNumber(value: maxSeq)], dataType: .int32)

        let tokSSeq = tokens.strides[1].intValue
        let tokSDim = tokens.strides[2].intValue
        let tokPtr  = tokens.dataPointer.assumingMemoryBound(to: Float32.self)
        memset(tokPtr, 0, tokens.strides[0].intValue * MemoryLayout<Float32>.stride)

        let allSQ  = allowed.strides[2].intValue
        let allSK  = allowed.strides[3].intValue
        let allPtr = allowed.dataPointer.assumingMemoryBound(to: Float32.self)
        memset(allPtr, 0, allowed.strides[0].intValue * MemoryLayout<Float32>.stride)

        let posS   = positions.strides[1].intValue
        let posPtr = positions.dataPointer.assumingMemoryBound(to: Float32.self)
        memset(posPtr, 0, positions.strides[0].intValue * MemoryLayout<Float32>.stride)

        let modS   = modalities.strides[1].intValue
        let modPtr = modalities.dataPointer.assumingMemoryBound(to: Int32.self)
        memset(modPtr, 0, modalities.strides[0].intValue * MemoryLayout<Int32>.stride)

        func writeEmbedding(row: Int, weights: [Float], tokenIndex: Int) {
            let srcOff = row * hidden
            let dstOff = tokenIndex * tokSSeq
            weights.withUnsafeBufferPointer { buf in
                guard let base = buf.baseAddress else { return }
                if tokSDim == 1 {
                    tokPtr.advanced(by: dstOff).update(from: base.advanced(by: srcOff), count: hidden)
                } else {
                    for d in 0..<hidden {
                        tokPtr[dstOff + d * tokSDim] = base[srcOff + d]
                    }
                }
            }
        }

        // 1. Populate static condition prefix (0..<106) ONCE
        for i in 0..<conditionLength {
            let isContent = (1...100).contains(i)
            let modalityID: Int32 = i <= 101 ? 1 : (i <= 103 ? 2 : 3)
            modPtr[i * modS] = modalityID

            let position: Float
            switch i {
            case 0:       position = 0
            case 1...100: position = Float(i)
            case 101:     position = 101
            case 102:     position = 0
            case 103:     position = 101
            case 104:     position = 0
            case 105:     position = 101
            default:      position = 0
            }
            posPtr[i * posS] = position

            if isContent {
                let code = Int(ppgCodes[i - 1])
                guard (0..<64).contains(code) else {
                    throw CardioPipelineError.invalidInput("PPG code out of range.")
                }
                writeEmbedding(row: code, weights: CardioLMWeights.codebookEmbedding, tokenIndex: i)
            } else {
                let specialID: Int
                switch i {
                case 0:   specialID = 0
                case 101: specialID = 1
                case 102: specialID = 2
                case 103: specialID = 3
                case 104: specialID = 4
                default:  specialID = 5
                }
                writeEmbedding(row: specialID, weights: CardioLMWeights.specialTokenEmbedding, tokenIndex: i)
            }
        }

        // Task token (index 106) & Target BOS (index 107) — static across all 100 steps
        writeEmbedding(row: Int(taskID), weights: CardioLMWeights.taskEmbedding, tokenIndex: 106)
        posPtr[106 * posS] = 0
        modPtr[106 * modS] = 0

        writeEmbedding(row: Int(2 * targetModality), weights: CardioLMWeights.specialTokenEmbedding, tokenIndex: 107)
        posPtr[107 * posS] = targetOffset
        modPtr[107 * modS] = targetModality + 1

        // Pre-fill static prefix of attention mask:
        // - Condition rows (0..<106): bidirectional across 0..<106
        for q in 0..<conditionLength {
            let rowBase = q * allSQ
            for k in 0..<conditionLength {
                allPtr[rowBase + k * allSK] = 1.0
            }
        }
        // - Task row (106): causal 0...106
        for k in 0...106 {
            allPtr[106 * allSQ + k * allSK] = 1.0
        }
        // - Target BOS row (107): causal 0...107
        for k in 0...107 {
            allPtr[107 * allSQ + k * allSK] = 1.0
        }

        let provider = try MLDictionaryFeatureProvider(dictionary: [
            "tokens": tokens,
            "allowed": allowed,
            "position_ids": positions,
            "modality_ids": modalities
        ])

        var generated = [Int32](repeating: 0, count: predictionLength)

        // 2. Autoregressive loop: incrementally write ONLY the 1 new token & 1 new attention row per step!
        for step in 0..<predictionLength {
            let actualLength = conditionLength + 2 + step

            if step > 0 {
                let tokenIndex = 107 + step // 108..207
                let prevCode = Int(generated[step - 1])
                writeEmbedding(row: prevCode, weights: CardioLMWeights.codebookEmbedding, tokenIndex: tokenIndex)
                posPtr[tokenIndex * posS] = targetOffset + Float(step)
                modPtr[tokenIndex * modS] = targetModality + 1

                let rowBase = tokenIndex * allSQ
                for k in 0...tokenIndex {
                    allPtr[rowBase + k * allSK] = 1.0
                }
            }

            let prediction = try transformerModel.prediction(from: provider)

            guard let logits = prediction.featureValue(for: "logits")?.multiArrayValue,
                  logits.shape.map(\.intValue) == [1, 208, 64] else {
                throw CardioPipelineError.invalidModelOutput("CardioLM logits [1,208,64]")
            }

            let targetRow = actualLength - 1
            var best = 0
            var bestValue = -Float.greatestFiniteMagnitude

            if logits.dataType == .float32 {
                let lSRow = logits.strides[1].intValue
                let lSCol = logits.strides[2].intValue
                let lPtr = logits.dataPointer.assumingMemoryBound(to: Float32.self)
                let rowBase = targetRow * lSRow
                for code in 0..<64 {
                    let value = lPtr[rowBase + code * lSCol]
                    if value > bestValue {
                        bestValue = value
                        best = code
                    }
                }
            } else {
                let rowOffset = targetRow * 64
                for code in 0..<64 {
                    let value = logits[rowOffset + code].floatValue
                    if value > bestValue {
                        bestValue = value
                        best = code
                    }
                }
            }
            generated[step] = Int32(best)
        }

        return generated
    }

    // MARK: - ECG Decoder (Stride-Safe Direct Pointer Access)

    private func runDecoder(codes: [Int32]) throws -> [Float] {
        guard codes.count == 100 else {
            throw CardioPipelineError.invalidInput("Expected exactly 100 ECG codes.")
        }

        let input = try MLMultiArray(shape: [1, 100, 1], dataType: .int32)
        let inStride = input.strides[1].intValue
        let inPtr = input.dataPointer.assumingMemoryBound(to: Int32.self)
        for i in 0..<100 {
            guard (0..<64).contains(Int(codes[i])) else {
                throw CardioPipelineError.invalidInput("ECG code out of range.")
            }
            inPtr[i * inStride] = codes[i]
        }

        let output = try decoder.model.prediction(
            from: MLDictionaryFeatureProvider(dictionary: ["codes": input])
        )

        guard let waveform = output.featureValue(for: "ecg")?.multiArrayValue,
              waveform.count == 500 else {
            throw CardioPipelineError.invalidModelOutput("ECGDecoder.ecg [1,500]")
        }

        if waveform.dataType == .float32 {
            let sLast = waveform.strides.last?.intValue ?? 1
            let wPtr = waveform.dataPointer.assumingMemoryBound(to: Float32.self)
            return (0..<500).map { wPtr[$0 * sLast] }
        }
        return (0..<500).map { waveform[$0].floatValue }
    }
}

// MARK: - Synthetic PPG Fixture

public extension OmniCardioPipeline {

    /// Deterministic synthetic PPG fixture. Not a physiological test signal.
    static func makeSyntheticPPG() -> [Float] {
        (0..<500).map { i in
            let t = Float(i) / 125.0
            return 0.35 * sin(2 * Float.pi * 1.2 * t)
                 + 0.08 * sin(2 * Float.pi * 2.4 * t)
                 + 0.015 * sin(2 * Float.pi * 0.2 * t)
        }
    }
}
