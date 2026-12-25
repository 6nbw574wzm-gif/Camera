#if DEBUG
import Foundation

/// One-click 14-day QA & screenshot seeder for HeartBeatLens.
/// Populates realistic 60+ fingertip scans (with Phase 7B HRV/Poincaré/APG + aligned 500-pt waveforms)
/// and read-only Apple Health context so Home, Trends, Insight, and Report can be inspected immediately.
@MainActor
enum HBLDebugMockSeeder {

    static func seedAllForQA(
        historyStore: ScanHistoryStore,
        profileStore: HBLUserProfileStore = .shared,
        healthSync: HBLHealthKitSyncService = .shared
    ) {
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)

        // Ensure a realistic 65-year-old profile for relative vascular age demonstrations
        profileStore.setAge(65)
        if profileStore.profile.biologicalSex == .unspecified {
            profileStore.profile.biologicalSex = .male
        }
        profileStore.profile.activityLevel = .moderate

        let specs: [(dayOffset: Int, hour: Int, min: Int, bpm: Double, rmssd: Double, vAge: Double, sqi: Double, sbp: Double, dbp: Double, rhythm: PPGVariabilityAnalyzer.RhythmRegularityStatus, bOverA: Double)] = [
            (0,  8, 25, 72, 48, 61.0, 0.86, 122, 78, .steady,   -0.54),
            (1, 20, 15, 70, 51, 60.5, 0.84, 120, 76, .steady,   -0.56),
            (1,  8, 10, 74, 45, 61.4, 0.81, 124, 79, .steady,   -0.52),
            (2,  8, 30, 73, 47, 61.2, 0.83, 123, 78, .steady,   -0.53),
            (3, 19, 50, 69, 53, 60.2, 0.88, 118, 75, .steady,   -0.58),
            (4,  8, 20, 75, 42, 62.0, 0.78, 126, 80, .variable, -0.49),
            (5, 20,  5, 71, 49, 61.1, 0.85, 121, 77, .steady,   -0.55),
            (6,  8, 15, 73, 46, 61.5, 0.80, 123, 78, .steady,   -0.53),
            (8,  8, 40, 76, 41, 62.2, 0.75, 127, 81, .steady,   -0.48),
            (9, 20, 10, 70, 52, 60.8, 0.87, 119, 76, .steady,   -0.56),
            (11, 8, 25, 72, 47, 61.3, 0.82, 122, 78, .steady,   -0.54),
            (13, 19, 45, 71, 50, 60.9, 0.84, 120, 77, .steady,  -0.55)
        ]

        var generated: [ScanHistoryRecord] = []
        for (idx, s) in specs.enumerated() {
            guard let day = cal.date(byAdding: .day, value: -s.dayOffset, to: todayStart),
                  let rawTS = cal.date(bySettingHour: s.hour, minute: s.min, second: 0, of: day) else { continue }
            let ts = min(rawTS, now.addingTimeInterval(-300))

            let waves = makeAlignedDemoWaveforms(bpm: s.bpm, sbp: s.sbp, dbp: s.dbp, seed: idx + 1)
            let poincare = makeDemoPoincarePoints(bpm: s.bpm, rmssd: s.rmssd, count: 22)
            let sd1 = s.rmssd / sqrt(2.0)
            let sd2 = sd1 * 1.48

            let record = ScanHistoryRecord(
                id: UUID(),
                timestamp: ts,
                chronologicalAge: profileStore.profile.effectiveAge,
                heartRateBPM: s.bpm,
                hrvRMSSD: s.rmssd,
                vascularAge: s.vAge,
                vascularAgeConverged: true,
                signalQuality: s.sqi,
                signalLabel: AppStrings.Confidence.localized(forQuality: s.sqi),
                ppg: waves.ppg,
                aiECG: waves.ecg,
                aiABP: waves.abp,
                systolicEstimate: s.sbp,
                diastolicEstimate: s.dbp,
                abpMeanEstimate: s.dbp + (s.sbp - s.dbp) / 3.0,
                ecgStatus: .available,
                abpStatus: .available,
                modelLabel: "CardioLM · on-device · AI-estimated",
                ppgSampleRateHz: 125,
                aiWaveformSampleRateHz: 125,
                schemaVersion: 2,
                source: .fingertip,
                canonicalPPG500: waves.ppg,
                pnn50Percent: min(45.0, max(6.0, (s.rmssd - 26.0) * 0.85)),
                sdnnMs: nil,
                poincareSD1Ms: sd1,
                poincareSD2Ms: sd2,
                poincarePoints: poincare,
                rhythmRegularityRaw: s.rhythm.rawValue,
                artifactRatio: s.rhythm == .steady ? 0.03 : 0.09,
                cleanBeatCount: 28,
                totalBeatCount: 29,
                apgBOverA: s.bOverA,
                apgDOverA: -0.32,
                apgAgingIndex: s.bOverA + 0.14,
                pulseRiseTimeMs: 148.0,
                pulseWidth50Ms: 268.0,
                optimalWindowScore: min(0.96, s.sqi + 0.06),
                optimalWindowSNRDb: 9.4,
                motionP95G: 0.014,
                note: nil
            )
            generated.append(record)
        }

        historyStore.replaceAllForDebug(generated)

        // Seed read-only Apple Health context (14 days)
        var dailyObs: [HBLDailyHealthObservation] = []
        for offset in 0..<14 {
            guard let day = cal.date(byAdding: .day, value: -offset, to: todayStart) else { continue }
            let phase = Double(offset) * 0.7
            dailyObs.append(
                HBLDailyHealthObservation(
                    day: day,
                    restingHeartRate: 63.0 + 2.2 * sin(phase),
                    hrvSDNN: 44.0 + 5.0 * cos(phase),
                    oxygenSaturation: 98.0,
                    sleepHours: 7.35 + 0.45 * sin(phase + 0.6)
                )
            )
        }

        let cuffBPs: [HBLAppleHealthBPReading] = [
            (0, 8, 5, 121, 77),
            (3, 8, 12, 119, 76),
            (7, 8, 20, 123, 79),
            (11, 8, 15, 120, 76)
        ].compactMap { item in
            guard let day = cal.date(byAdding: .day, value: -item.0, to: todayStart),
                  let rawDT = cal.date(bySettingHour: item.1, minute: item.2, second: 0, of: day) else { return nil }
            let dt = min(rawDT, now.addingTimeInterval(-300))
            return HBLAppleHealthBPReading(
                id: UUID(),
                date: dt,
                systolic: item.3,
                diastolic: item.4,
                sourceName: "Omron Connect"
            )
        }

        let hkSummary = HBLAppleHealthSummary(
            restingHeartRate: 63,
            heartRate: 71,
            hrvSDNN: 46,
            spo2: 98,
            respiratoryRate: 15,
            stepsToday: 6280,
            sleepHours: 7.45,
            latestCuffSystolic: cuffBPs.first?.systolic,
            latestCuffDiastolic: cuffBPs.first?.diastolic,
            latestCuffDate: cuffBPs.first?.date,
            latestCuffSourceName: cuffBPs.first?.sourceName
        )

        healthSync.applyMockHealthData(
            summary: hkSummary,
            observations: dailyObs,
            cuffBPs: cuffBPs,
            profileStore: profileStore
        )
    }

    static func clearAllMockData(
        historyStore: ScanHistoryStore,
        healthSync: HBLHealthKitSyncService = .shared,
        profileStore: HBLUserProfileStore = .shared
    ) {
        historyStore.deleteAll()
        healthSync.clearCachedHealthData()
        healthSync.disconnect(profileStore: profileStore)
    }

    // MARK: - Synthetic Aligned 500-Sample Demo Traces (DEBUG QA Only)

    private static func makeAlignedDemoWaveforms(
        bpm: Double,
        sbp: Double,
        dbp: Double,
        seed: Int
    ) -> (ppg: [Double], ecg: [Double], abp: [Double]) {
        let count = 500
        let fs = 125.0
        let period = 60.0 / max(45.0, bpm)
        let phaseOffset = Double(seed % 5) * 0.08

        var ppg = [Double](repeating: 0, count: count)
        var ecg = [Double](repeating: 0, count: count)
        var abp = [Double](repeating: 0, count: count)

        for i in 0..<count {
            let t = Double(i) / fs
            let rawCycle = (t / period + phaseOffset).truncatingRemainder(dividingBy: 1.0)
            let p = rawCycle < 0 ? rawCycle + 1.0 : rawCycle

            // ECG-like P-QRS-T demo trace (for QA UI preview only)
            let pWave = 0.12 * exp(-pow((p - 0.12) / 0.032, 2.0))
            let qWave = -0.14 * exp(-pow((p - 0.21) / 0.010, 2.0))
            let rWave = 1.05 * exp(-pow((p - 0.235) / 0.013, 2.0))
            let sWave = -0.24 * exp(-pow((p - 0.262) / 0.012, 2.0))
            let tWave = 0.28 * exp(-pow((p - 0.46) / 0.055, 2.0))
            ecg[i] = pWave + qWave + rWave + sWave + tWave

            // Delayed PPG optical pulse
            let ppgPhase = (p + 0.80).truncatingRemainder(dividingBy: 1.0)
            let sysPPG = exp(-pow((ppgPhase - 0.22) / 0.085, 2.0))
            let dicPPG = 0.34 * exp(-pow((ppgPhase - 0.48) / 0.115, 2.0))
            ppg[i] = (sysPPG + dicPPG) * 1.4 - 0.5

            // Delayed ABP pressure-like wave in mmHg
            let abpPhase = (p + 0.85).truncatingRemainder(dividingBy: 1.0)
            let sysABP = exp(-pow((abpPhase - 0.20) / 0.080, 2.0))
            let notch = 0.38 * exp(-pow((abpPhase - 0.45) / 0.130, 2.0))
            let normABP = min(1.0, max(0.0, (sysABP + notch) / 1.06))
            abp[i] = dbp + normABP * (sbp - dbp)
        }

        return (ppg, ecg, abp)
    }

    private static func makeDemoPoincarePoints(bpm: Double, rmssd: Double, count: Int) -> [HBLPoincarePoint] {
        let baseIBI = 60_000.0 / max(45.0, bpm)
        var points: [HBLPoincarePoint] = []
        points.reserveCapacity(count)
        var prev = baseIBI
        for i in 0..<count {
            let delta = sin(Double(i) * 1.35) * (rmssd * 0.65) + cos(Double(i) * 0.55) * (rmssd * 0.35)
            let next = baseIBI + delta
            points.append(HBLPoincarePoint(ibiN: prev, ibiNPlus1: next))
            prev = next
        }
        return points
    }
}
#endif
