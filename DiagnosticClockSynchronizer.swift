import Foundation
import CoreMedia
import QuartzCore

/// Phase 7A 双时钟域显式对齐器：
/// - 相机帧使用 CMSampleBufferGetPresentationTimeStamp (媒体时钟 CMTime)
/// - CoreMotion 使用 deviceMotion.timestamp (系统运行时间 TimeInterval)
/// - 绝不假设两时钟域零偏移或同一基准；分别保存原始时间戳，在会话启动瞬间建立锚点并映射至统一相对时间轴
final class DiagnosticClockSynchronizer: @unchecked Sendable {

    struct ClockAnchor: Codable, Sendable {
        let sessionStartISO8601: String
        let mediaAnchorSec: Double          // CACurrentMediaTime()
        let systemUptimeAnchorSec: Double   // ProcessInfo.processInfo.systemUptime
        let firstCameraPTSValue: Int64?
        let firstCameraPTSTimescale: Int32?
        let firstCameraPTSSec: Double?
        let firstMotionTimestampSec: Double?
        let estimatedCameraToUptimeOffsetSec: Double?
    }

    private let lock = NSLock()
    private var sessionStartISO: String = ""
    private var mediaAnchor: Double = 0
    private var uptimeAnchor: Double = 0
    private var firstCameraCMTime: CMTime?
    private var firstCameraUptimeAtArrival: Double?
    private var firstMotionTimestamp: Double?
    private var firstMotionUptimeAtArrival: Double?

    func resetForNewSession() {
        lock.lock()
        defer { lock.unlock() }
        let iso = ISO8601DateFormatter()
        sessionStartISO = iso.string(from: Date())
        mediaAnchor = CACurrentMediaTime()
        uptimeAnchor = ProcessInfo.processInfo.systemUptime
        firstCameraCMTime = nil
        firstCameraUptimeAtArrival = nil
        firstMotionTimestamp = nil
        firstMotionUptimeAtArrival = nil
    }

    /// 映射相机原始 CMTime 至统一相对时间轴（秒），同时首次调用时锁定相机时钟锚点
    func mapCameraPTS(_ pts: CMTime) -> Double {
        lock.lock()
        defer { lock.unlock() }
        let sec = pts.seconds.isFinite ? pts.seconds : 0.0
        if firstCameraCMTime == nil, pts.isValid, sec > 0 {
            firstCameraCMTime = pts
            firstCameraUptimeAtArrival = ProcessInfo.processInfo.systemUptime
        }
        guard let first = firstCameraCMTime else {
            return max(0.0, ProcessInfo.processInfo.systemUptime - uptimeAnchor)
        }
        let cameraDelta = sec - first.seconds
        let baseOffset = (firstCameraUptimeAtArrival ?? uptimeAnchor) - uptimeAnchor
        return baseOffset + cameraDelta
    }

    /// 映射 CoreMotion 原始 timestamp 至统一相对时间轴（秒）
    func mapMotionTimestamp(_ rawTimestamp: TimeInterval) -> Double {
        lock.lock()
        defer { lock.unlock() }
        if firstMotionTimestamp == nil, rawTimestamp.isFinite, rawTimestamp > 0 {
            firstMotionTimestamp = rawTimestamp
            firstMotionUptimeAtArrival = ProcessInfo.processInfo.systemUptime
        }
        guard let first = firstMotionTimestamp else {
            return max(0.0, ProcessInfo.processInfo.systemUptime - uptimeAnchor)
        }
        let motionDelta = rawTimestamp - first
        let baseOffset = (firstMotionUptimeAtArrival ?? uptimeAnchor) - uptimeAnchor
        return baseOffset + motionDelta
    }

    func currentRelativeUptime() -> Double {
        lock.lock()
        let anchor = uptimeAnchor
        lock.unlock()
        return max(0.0, ProcessInfo.processInfo.systemUptime - anchor)
    }

    func snapshotAnchor() -> ClockAnchor {
        lock.lock()
        defer { lock.unlock() }
        let camOffset: Double? = {
            if let cam = firstCameraCMTime, let arr = firstCameraUptimeAtArrival, cam.seconds.isFinite {
                return arr - cam.seconds
            }
            return nil
        }()
        return ClockAnchor(
            sessionStartISO8601: sessionStartISO,
            mediaAnchorSec: mediaAnchor,
            systemUptimeAnchorSec: uptimeAnchor,
            firstCameraPTSValue: firstCameraCMTime?.value,
            firstCameraPTSTimescale: firstCameraCMTime?.timescale,
            firstCameraPTSSec: firstCameraCMTime?.seconds,
            firstMotionTimestampSec: firstMotionTimestamp,
            estimatedCameraToUptimeOffsetSec: camOffset
        )
    }
}
