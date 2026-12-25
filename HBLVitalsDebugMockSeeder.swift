#if DEBUG
import Foundation

// MARK: - DEBUG QA Multi-Vital & Care Mock Seeder
// Generates realistic, source-segregated 30-day senior clinical data for:
// - Manual Cuff Blood Pressure (.manualCuff)
// - Manual Meter Blood Glucose (.manualGlucometer)
// - Manual Oximeter SpO2 (.manualOximeter)
// - Care Medications & Measurement Alarms

@MainActor
enum HBLVitalsDebugMockSeeder {

    struct SeedReport: Equatable {
        let bpCount: Int
        let glucoseCount: Int
        let oxygenCount: Int
        let medicationCount: Int
        let alarmCount: Int
    }

    /// Seeds 30 days of realistic Blood Pressure, Blood Glucose, and SpO2 manual readings
    /// with authentic circadian variation and a few calm notice days so Coach 6-channel trends,
    /// 30-day matrices, Home thermal slips, and Report clipboards can be QA-tested immediately.
    @discardableResult
    static func seedMultiVitalsForQA(
        vitalsStore: HBLVitalsStore = .shared,
        days: Int = 30,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> SeedReport {
        vitalsStore.clearAllManualVitals()

        let totalDays = max(7, min(90, days))
        var bpAdded = 0
        var gluAdded = 0
        var o2Added = 0

        // Seed oldest -> newest so latest records sit naturally at the top
        for offset in stride(from: totalDays - 1, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { continue }
            let wave = sin(Double(offset) * 0.55)
            let isMildNoticeDay = (offset == 4 || offset == 12 || offset == 21)

            // 1. Morning Blood Pressure (Manual Cuff · ~08:15)
            let amSys = isMildNoticeDay ? 136 : Int((118.0 + wave * 4.5).rounded())
            let amDia = isMildNoticeDay ? 86 : Int((76.0 + wave * 2.5).rounded())
            let amPulse = Int((70.0 + cos(Double(offset) * 0.4) * 3.0).rounded())
            if let amDate = calendar.date(bySettingHour: 8, minute: 15, second: 0, of: day), amDate <= now {
                if vitalsStore.addManualBloodPressure(systolic: amSys, diastolic: amDia, pulse: amPulse, date: amDate) != nil {
                    bpAdded += 1
                }
            }

            // 2. Evening Blood Pressure (Manual Cuff · ~19:45, most days)
            if offset % 3 != 2,
               let pmDate = calendar.date(bySettingHour: 19, minute: 45, second: 0, of: day),
               pmDate <= now {
                let pmSys = isMildNoticeDay ? 134 : Int((121.0 + wave * 4.0).rounded())
                let pmDia = isMildNoticeDay ? 84 : Int((77.0 + wave * 2.0).rounded())
                let pmPulse = Int((73.0 + sin(Double(offset) * 0.6) * 3.0).rounded())
                if vitalsStore.addManualBloodPressure(systolic: pmSys, diastolic: pmDia, pulse: pmPulse, date: pmDate) != nil {
                    bpAdded += 1
                }
            }

            // 3. Blood Glucose (Manual Meter · Fasting morning + periodic post-lunch)
            let fastingMgDl = (offset == 6 || offset == 17) ? 128.0 : (96.0 + wave * 5.0).rounded()
            if let fastDate = calendar.date(bySettingHour: 7, minute: 50, second: 0, of: day), fastDate <= now {
                _ = vitalsStore.addManualGlucose(valueMgDl: fastingMgDl, context: .fasting, date: fastDate)
                gluAdded += 1
            }

            if offset % 2 == 0,
               let postDate = calendar.date(bySettingHour: 13, minute: 30, second: 0, of: day),
               postDate <= now {
                let postMgDl = (offset == 10) ? 162.0 : (122.0 + cos(Double(offset) * 0.5) * 9.0).rounded()
                _ = vitalsStore.addManualGlucose(valueMgDl: postMgDl, context: .afterMeal, date: postDate)
                gluAdded += 1
            }

            // 4. Blood Oxygen SpO2 (Manual Oximeter · ~09:00)
            if let o2Date = calendar.date(bySettingHour: 9, minute: 5, second: 0, of: day), o2Date <= now {
                let spo2Val = (offset == 9) ? 93 : (97 + (offset % 3 == 0 ? 1 : (offset % 4 == 0 ? -1 : 0)))
                let clampedO2 = min(99, max(93, spo2Val))
                _ = vitalsStore.addManualOxygen(spo2: clampedO2, pulse: amPulse, date: o2Date)
                o2Added += 1
            }
        }

        // Ensure today's crisp hero readings exist even if QA runs early in the morning (before 08:15)
        if vitalsStore.todayBloodPressureRecords(now: now, calendar: calendar).isEmpty {
            if vitalsStore.addManualBloodPressure(systolic: 118, diastolic: 76, pulse: 72, date: now) != nil {
                bpAdded += 1
            }
        }
        if vitalsStore.todayGlucoseCount(now: now, calendar: calendar) == 0 {
            _ = vitalsStore.addManualGlucose(valueMgDl: 102, context: .fasting, date: now)
            gluAdded += 1
        }
        if vitalsStore.todayOxygenCount(now: now, calendar: calendar) == 0 {
            _ = vitalsStore.addManualOxygen(spo2: 98, pulse: 72, date: now)
            o2Added += 1
        }

        return SeedReport(
            bpCount: bpAdded,
            glucoseCount: gluAdded,
            oxygenCount: o2Added,
            medicationCount: 0,
            alarmCount: 0
        )
    }

    /// Seeds realistic Care medications (morning taken ✓, evening waiting capsule) and check alarm schedules.
    @discardableResult
    static func seedCareMockData(
        medicationService: HBLMedicationService = .shared,
        reminderService: HBLReminderService = .shared,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> (medications: Int, alarms: Int) {
        // Clear existing meds & custom alarms cleanly
        for existing in medicationService.medications {
            medicationService.deleteMedication(id: existing.id)
        }
        for alarm in reminderService.customAlarms {
            reminderService.deleteCustomAlarm(id: alarm.id)
        }

        let morning8 = HBLClockTime(hour: 8, minute: 0)
        let evening20 = HBLClockTime(hour: 20, minute: 0)

        let amlodipine = HBLMedication(
            name: "Amlodipine",
            doseAmount: "5",
            doseUnit: .mg,
            dailyTimes: [morning8, evening20],
            weekdays: HBLWeekday.allDaysSet,
            startDate: calendar.date(byAdding: .day, value: -14, to: now) ?? now,
            isOngoing: true,
            iconStyle: .pill,
            iconColor: .teal
        )

        let metformin = HBLMedication(
            name: "Metformin",
            doseAmount: "500",
            doseUnit: .mg,
            dailyTimes: [HBLClockTime(hour: 8, minute: 30), HBLClockTime(hour: 19, minute: 30)],
            weekdays: HBLWeekday.allDaysSet,
            startDate: calendar.date(byAdding: .day, value: -14, to: now) ?? now,
            isOngoing: true,
            iconStyle: .capsule,
            iconColor: .amber
        )

        medicationService.addMedication(amlodipine)
        medicationService.addMedication(metformin)

        // Mark past 6 days taken for realistic ~92% adherence, plus today's morning dose taken (matching 1/2 render)
        for dayOffset in 1...6 {
            if let pastDay = calendar.date(byAdding: .day, value: -dayOffset, to: now) {
                medicationService.markTaken(medicationID: amlodipine.id, time: morning8, on: pastDay)
                if dayOffset != 3 {
                    medicationService.markTaken(medicationID: amlodipine.id, time: evening20, on: pastDay)
                }
                medicationService.markTaken(medicationID: metformin.id, time: HBLClockTime(hour: 8, minute: 30), on: pastDay)
                medicationService.markTaken(medicationID: metformin.id, time: HBLClockTime(hour: 19, minute: 30), on: pastDay)
            }
        }
        medicationService.markTaken(medicationID: amlodipine.id, time: morning8, on: now)
        medicationService.markTaken(medicationID: metformin.id, time: HBLClockTime(hour: 8, minute: 30), on: now)

        // Configure built-in BP alarm schedule (08:30) and seed Glucose (12:00) + SpO2 (21:00) schedules
        reminderService.setSchedule(.morning, hour: 8, minute: 30, weekdays: HBLWeekday.allDaysSet)
        Task { @MainActor in
            _ = await reminderService.addCustomAlarm(
                title: AppStrings.CareEngine.presetGlucoseCheck,
                hour: 12,
                minute: 0,
                metricType: .bloodGlucose
            )
            _ = await reminderService.addCustomAlarm(
                title: AppStrings.CareEngine.presetSpO2Check,
                hour: 21,
                minute: 0,
                metricType: .bloodOxygen
            )
        }

        return (medications: 2, alarms: 3)
    }

    /// Cleanly wipes all manual BP/Glucose/SpO2 mock records, medications, and custom alarms.
    static func clearVitalsAndCareMockData(
        vitalsStore: HBLVitalsStore = .shared,
        medicationService: HBLMedicationService = .shared,
        reminderService: HBLReminderService = .shared
    ) {
        vitalsStore.clearAllManualVitals()

        for med in medicationService.medications {
            medicationService.deleteMedication(id: med.id)
        }

        for alarm in reminderService.customAlarms {
            reminderService.deleteCustomAlarm(id: alarm.id)
        }

        Task { @MainActor in
            _ = await reminderService.setEnabled(.morning, enabled: false)
            _ = await reminderService.setEnabled(.evening, enabled: false)
            _ = await reminderService.setEnabled(.wakeUp, enabled: false)
        }
    }
}
#endif
