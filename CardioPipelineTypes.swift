
import Foundation
import CoreML

public enum CardioPipelineError: Error, LocalizedError {

    case invalidWeights
    case invalidModelOutput(String)
    case invalidInput(String)

    public var errorDescription: String? {

        switch self {

        case .invalidWeights:
            return "OmniCardio embedding/codebook weights have invalid dimensions."

        case .invalidModelOutput(let name):
            return "Core ML output missing or invalid: \(name)"

        case .invalidInput(let message):
            return message
        }
    }
}

public struct CardioPipelineResult {

    /// 500 reconstructed ECG samples.
    public let ecg: [Float]

    /// 100 generated discrete ECG codes.
    public let generatedCodes: [Int32]
}

@inline(__always)
func makeArray(
    _ shape: [NSNumber],
    dataType: MLMultiArrayDataType = .float32
) throws -> MLMultiArray {

    try MLMultiArray(
        shape: shape,
        dataType: dataType
    )
}

@inline(__always)
func setFloat(
    _ array: MLMultiArray,
    _ index: Int,
    _ value: Float
) {

    array[index] = NSNumber(value: value)
}

@inline(__always)
func setInt(
    _ array: MLMultiArray,
    _ index: Int,
    _ value: Int32
) {

    array[index] = NSNumber(value: value)
}

@inline(__always)
func floatValue(
    _ array: MLMultiArray,
    _ index: Int
) -> Float {

    array[index].floatValue
}

public struct CardioABPResult {

    /// 500 normalized ABP samples.
    public let normalizedABP: [Float]

    /// 500 estimated arterial pressure samples in mmHg.
    public let abpMMHg: [Float]

    /// 100 generated discrete ABP Q0 codes.
    public let generatedCodes: [Int32]

    public init(
        normalizedABP: [Float],
        abpMMHg: [Float],
        generatedCodes: [Int32]
    ) {
        self.normalizedABP = normalizedABP
        self.abpMMHg = abpMMHg
        self.generatedCodes = generatedCodes
    }
}
