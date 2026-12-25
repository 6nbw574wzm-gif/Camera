import Foundation
import CoreMotion

/// Phase 7A CoreMotion 三轴运动记录器（保留原始 timestamp 并映射到统一诊断时间轴）
final class MotionDiagnosticsRecorder: @unchecked Sendable {

    struct MotionSample: Codable, Sendable {
        let rawTimestampSec: Double
        let relativeTimeSec: Double
        let userAccX: Double
        let userAccY: Double
        let userAccZ: Double
        let accMagnitudeG: Double
        let gyroX: Double
        let gyroY: Double
        let gyroZ: Double
        let gyroMagnitudeRadS: Double

        enum CodingKeys: String, CodingKey {
            case rawTimestampSec = "raw_ts_sec"
            case relativeTimeSec = "relative_time_sec"
            case userAccX = "ax"
            case userAccY = "ay"
            case userAccZ = "az"
            case accMagnitudeG = "acc_mag_g"
            case gyroX = "gx"
            case gyroY = "gy"
            case gyroZ = "gz"
            case gyroMagnitudeRadS = "gyro_mag"
        }
    }

    struct MotionSummary: Codable, Sendable {
        let sampleCount: Int
        let meanAccMagG: Double
        let p95AccMagG: Double
        let maxAccMagG: Double
        let meanGyroMagRadS: Double

        enum CodingKeys: String, CodingKey {
            case sampleCount = "sample_count"
            case meanAccMagG = "mean_acc_mag_g"
            case p95AccMagG = "p95_acc_mag_g"
            case maxAccMagG = "max_acc_mag_g"
            case meanGyroMagRadS = "mean_gyro_mag_rad_s"
        }
    }

    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.heartbeatlens.phase7a.motion"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .utility
        return q
    }()

    private let lock = NSLock()
    private var samples: [MotionSample] = []
    private weak var clockSync: DiagnosticClockSynchronizer?

    func start(clockSync: DiagnosticClockSynchronizer, updateHz: Double = 50.0) {
        stop()
        self.clockSync = clockSync
        lock.lock()
        samples.removeAll(keepingCapacity: true)
        samples.reserveCapacity(Int(updateHz * 65))
        lock.unlock()

        guard manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / max(10.0, updateHz)
        manager.startDeviceMotionUpdates(to: queue) { [weak self] motion, _ in
            guard let self, let m = motion else { return }
            let ax = m.userAcceleration.x
            let ay = m.userAcceleration.y
            let az = m.userAcceleration.z
            let aMag = sqrt(ax * ax + ay * ay + az * az)
            let gx = m.rotationRate.x
            let gy = m.rotationRate.y
            let gz = m.rotationRate.z
            let gMag = sqrt(gx * gx + gy * gy + gz * gz)
            let rel = self.clockSync?.mapMotionTimestamp(m.timestamp) ?? 0.0

            let s = MotionSample(
                rawTimestampSec: m.timestamp,
                relativeTimeSec: rel,
                userAccX: ax,
                userAccY: ay,
                userAccZ: az,
                accMagnitudeG: aMag,
                gyroX: gx,
                gyroY: gy,
                gyroZ: gz,
                gyroMagnitudeRadS: gMag
            )
            self.lock.lock()
            self.samples.append(s)
            self.lock.unlock()
        }
    }

    func stop() {
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
    }

    func snapshot() -> (samples: [MotionSample], summary: MotionSummary) {
        lock.lock()
        let copy = samples
        lock.unlock()

        guard !copy.isEmpty else {
            return (copy, MotionSummary(sampleCount: 0, meanAccMagG: 0, p95AccMagG: 0, maxAccMagG: 0, meanGyroMagRadS: 0))
        }
        let accs = copy.map(\.accMagnitudeG).sorted()
        let meanAcc = accs.reduce(0, +) / Double(accs.count)
        let p95Idx = min(accs.count - 1, Int(Double(accs.count) * 0.95))
        let meanGyro = copy.reduce(0.0) { $0 + $1.gyroMagnitudeRadS } / Double(copy.count)
        return (
            copy,
            MotionSummary(
                sampleCount: copy.count,
                meanAccMagG: meanAcc,
                p95AccMagG: accs[p95Idx],
                maxAccMagG: accs.last ?? 0,
                meanGyroMagRadS: meanGyro
            )
        )
    }
}
