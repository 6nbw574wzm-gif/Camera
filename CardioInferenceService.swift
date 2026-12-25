import Foundation
import CoreML

struct CardioInferenceSnapshot: Sendable {
    let ecg: [Float]
    let abp: [Float]
    let ecgCodes: [Int32]
    let abpCodes: [Int32]
    let inferenceDuration: TimeInterval
}

/// Owns the Core ML pipeline and serializes model execution away from the UI actor.
actor CardioInferenceService {
    private let pipeline: OmniCardioPipeline

    init(configuration: MLModelConfiguration = MLModelConfiguration()) throws {
        self.pipeline = try OmniCardioPipeline(configuration: configuration)
    }

    func infer(ppgWindow: [Float]) throws -> CardioInferenceSnapshot {
        guard ppgWindow.count == 500 else {
            throw CardioPipelineError.invalidInput("Inference requires one 500-sample (4-second) PPG window.")
        }
        guard ppgWindow.allSatisfy(\.isFinite) else {
            throw CardioPipelineError.invalidInput("PPG window contains non-finite samples.")
        }

        let start = Date()
        // Shared PPG encoder + Q0 quantization pass feeding both ECG and ABP branches.
        let both = try pipeline.predictBoth(ppg: ppgWindow, taskID: 2)

        return CardioInferenceSnapshot(
            ecg: both.ecg.ecg,
            abp: both.abp.abpMMHg,
            ecgCodes: both.ecg.generatedCodes,
            abpCodes: both.abp.generatedCodes,
            inferenceDuration: Date().timeIntervalSince(start)
        )
    }
}
