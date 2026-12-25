import Foundation

/// Unified, immutable output contract produced at the end of a fingertip scan session.
/// Replaces ad-hoc multi-parameter closures between VascularScanView and HeartBeatLensApp,
/// ensuring Phase 7B metrics and canonical aligned 500-sample waveforms persist atomically.
struct CompletedScanBundle: Sendable {
    let report: VascularScanReport
    let phase7B: Phase7BAnalysisResult?
    let livePPG: [Float]
    let canonicalPPG500: [Float]
    let aiECG500: [Float]
    let aiABP500: [Float]
    let abpMetrics: CardioABPMetrics?
    let wasRefinedWithOptimalWindow: Bool

    /// Converts this completed scan into a durable v2 `ScanHistoryRecord`.
    func makeHistoryRecord(profile: HBLUserProfile? = nil) -> ScanHistoryRecord {
        let ecgOK = aiECG500.count == 500 && aiECG500.allSatisfy(\.isFinite)
        let abpOK = aiABP500.count == 500 && aiABP500.allSatisfy(\.isFinite) && abpMetrics != nil
        let hasCanonicalPPG = canonicalPPG500.count == 500 && canonicalPPG500.allSatisfy(\.isFinite)

        let storedPPG: [Double] = hasCanonicalPPG
            ? canonicalPPG500.map(Double.init)
            : livePPG.map(Double.init)
        let storedPPGRate: Double = hasCanonicalPPG ? 125.0 : 30.0

        var record = ScanHistoryRecord(
            id: report.id,
            timestamp: report.timestamp,
            chronologicalAge: profile?.effectiveAge ?? report.userChronologicalAge,
            heartRateBPM: report.aggregatedBPM,
            hrvRMSSD: report.aggregatedHRV,
            vascularAge: report.aggregatedVascularAge,
            vascularAgeConverged: report.isVascularAgeConverged,
            signalQuality: report.averageSignalQuality,
            signalLabel: report.signalConfidenceLabel,
            ppg: storedPPG,
            aiECG: ecgOK ? aiECG500.map(Double.init) : [],
            aiABP: abpOK ? aiABP500.map(Double.init) : [],
            systolicEstimate: abpOK ? abpMetrics?.systolic : nil,
            diastolicEstimate: abpOK ? abpMetrics?.diastolic : nil,
            abpMeanEstimate: abpOK ? abpMetrics?.mean : nil,
            ecgStatus: ecgOK ? .available : .unavailable,
            abpStatus: abpOK ? .available : .unavailable,
            modelLabel: wasRefinedWithOptimalWindow
                ? "CardioLM · optimal-window · AI-estimated"
                : "CardioLM · on-device · AI-estimated",
            ppgSampleRateHz: storedPPGRate,
            aiWaveformSampleRateHz: 125.0,
            schemaVersion: 2,
            source: .fingertip,
            canonicalPPG500: hasCanonicalPPG ? canonicalPPG500.map(Double.init) : nil
        )

        record.attachPhase7B(phase7B)
        return record
    }
}
