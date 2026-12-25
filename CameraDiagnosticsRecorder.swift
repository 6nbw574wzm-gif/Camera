import Foundation
import AVFoundation
import CoreMedia

/// Phase 7A 逐帧相机 PTS、帧率统计与全量曝光/锁定状态记录器
final class CameraDiagnosticsRecorder: @unchecked Sendable {

    struct CameraFrameRecord: Codable, Sendable {
        let frameIndex: Int
        let rawPTSValue: Int64
        let rawPTSTimescale: Int32
        let rawPTSFlags: UInt32
        let rawPTSSec: Double
        let relativeTimeSec: Double
        let dtMs: Double
        let rMean: Double
        let gMean: Double
        let bMean: Double
        let exposureDurationSec: Double
        let iso: Float
        let wbGainRed: Float
        let wbGainGreen: Float
        let wbGainBlue: Float
        let exposureMode: String
        let whiteBalanceMode: String
        let focusMode: String
        let isAdjustingExposure: Bool
        let isAdjustingWhiteBalance: Bool
        let isAdjustingFocus: Bool
        let isTorchActive: Bool
        let torchLevel: Float

        enum CodingKeys: String, CodingKey {
            case frameIndex = "frame_index"
            case rawPTSValue = "raw_pts_value"
            case rawPTSTimescale = "raw_pts_timescale"
            case rawPTSFlags = "raw_pts_flags"
            case rawPTSSec = "raw_pts_sec"
            case relativeTimeSec = "relative_time_sec"
            case dtMs = "dt_ms"
            case rMean = "r"
            case gMean = "g"
            case bMean = "b"
            case exposureDurationSec = "exposure_duration_sec"
            case iso
            case wbGainRed = "wb_r"
            case wbGainGreen = "wb_g"
            case wbGainBlue = "wb_b"
            case exposureMode = "exp_mode"
            case whiteBalanceMode = "wb_mode"
            case focusMode = "focus_mode"
            case isAdjustingExposure = "adj_exp"
            case isAdjustingWhiteBalance = "adj_wb"
            case isAdjustingFocus = "adj_focus"
            case isTorchActive = "torch_active"
            case torchLevel = "torch_level"
        }
    }

    struct FrameRateSummary: Codable, Sendable {
        let targetFPS: Int
        let totalFrames: Int
        let durationSec: Double
        let actualAvgFPS: Double
        let meanDtMs: Double
        let jitterStdMs: Double
        let maxDtMs: Double
        let droppedFrameCount: Int
        let droppedFrameRate: Double
        let isMonotonicPTS: Bool
        let meanISO: Double
        let meanExposureDurationMs: Double
        let torchActiveRatio: Double

        enum CodingKeys: String, CodingKey {
            case targetFPS = "target_fps"
            case totalFrames = "total_frames"
            case durationSec = "duration_sec"
            case actualAvgFPS = "actual_avg_fps"
            case meanDtMs = "mean_dt_ms"
            case jitterStdMs = "jitter_std_ms"
            case maxDtMs = "max_dt_ms"
            case droppedFrameCount = "dropped_frame_count"
            case droppedFrameRate = "dropped_frame_rate"
            case isMonotonicPTS = "is_monotonic_pts"
            case meanISO = "mean_iso"
            case meanExposureDurationMs = "mean_exposure_duration_ms"
            case torchActiveRatio = "torch_active_ratio"
        }
    }

    struct LiveStats: Sendable {
        let actualFPS: Double
        let jitterMs: Double
        let droppedFrames: Int
        let currentISO: Float
        let currentExposureMs: Double
    }

    private let lock = NSLock()
    private var isRecording = false
    private var targetFPS: Int = 30
    private var frames: [CameraFrameRecord] = []
    private var lastRawPTSSec: Double?
    private var monotonic = true
    private var droppedCount = 0

    // 实时滑动窗口（用于 Debug 抽屉观测）
    private var recentDtMs: [Double] = []
    private var latestISO: Float = 0
    private var latestExposureMs: Double = 0

    func startRecording(targetFPS: Int) {
        lock.lock()
        defer { lock.unlock() }
        self.targetFPS = targetFPS
        self.frames.removeAll(keepingCapacity: true)
        self.frames.reserveCapacity(targetFPS * 65)
        self.lastRawPTSSec = nil
        self.monotonic = true
        self.droppedCount = 0
        self.recentDtMs.removeAll(keepingCapacity: true)
        self.isRecording = true
    }

    func stopRecording() {
        lock.lock()
        self.isRecording = false
        lock.unlock()
    }

    func recordFrame(
        pts: CMTime,
        relativeTimeSec: Double,
        r: Double,
        g: Double,
        b: Double,
        device: AVCaptureDevice?
    ) {
        let rawSec = pts.seconds.isFinite ? pts.seconds : 0.0
        let expSec = device?.exposureDuration.seconds ?? 0.0
        let iso = device?.iso ?? 0.0
        let wb = device?.deviceWhiteBalanceGains ?? AVCaptureDevice.WhiteBalanceGains(redGain: 1, greenGain: 1, blueGain: 1)
        let expMode = Self.modeString(device?.exposureMode)
        let wbMode = Self.wbModeString(device?.whiteBalanceMode)
        let focusMode = Self.focusModeString(device?.focusMode)
        let adjExp = device?.isAdjustingExposure ?? false
        let adjWB = device?.isAdjustingWhiteBalance ?? false
        let adjFocus = device?.isAdjustingFocus ?? false
        let torchOn = device?.isTorchActive ?? false
        let torchLvl = device?.torchLevel ?? 0.0

        lock.lock()
        defer { lock.unlock() }

        latestISO = iso
        latestExposureMs = expSec * 1000.0

        let expectedDtMs = 1000.0 / Double(max(targetFPS, 1))
        var dtMs = 0.0
        if let prev = lastRawPTSSec {
            dtMs = (rawSec - prev) * 1000.0
            if dtMs <= 0.0 {
                monotonic = false
            } else if dtMs > expectedDtMs * 1.55 {
                let missed = max(1, Int((dtMs / expectedDtMs).rounded()) - 1)
                droppedCount += missed
            }
            if dtMs > 0 {
                recentDtMs.append(dtMs)
                if recentDtMs.count > 60 { recentDtMs.removeFirst() }
            }
        }
        lastRawPTSSec = rawSec

        guard isRecording else { return }

        let rec = CameraFrameRecord(
            frameIndex: frames.count,
            rawPTSValue: pts.value,
            rawPTSTimescale: pts.timescale,
            rawPTSFlags: pts.flags.rawValue,
            rawPTSSec: rawSec,
            relativeTimeSec: relativeTimeSec,
            dtMs: dtMs,
            rMean: r,
            gMean: g,
            bMean: b,
            exposureDurationSec: expSec.isFinite ? expSec : 0.0,
            iso: iso,
            wbGainRed: wb.redGain,
            wbGainGreen: wb.greenGain,
            wbGainBlue: wb.blueGain,
            exposureMode: expMode,
            whiteBalanceMode: wbMode,
            focusMode: focusMode,
            isAdjustingExposure: adjExp,
            isAdjustingWhiteBalance: adjWB,
            isAdjustingFocus: adjFocus,
            isTorchActive: torchOn,
            torchLevel: torchLvl
        )
        frames.append(rec)
    }

    func currentLiveStats() -> LiveStats {
        lock.lock()
        defer { lock.unlock() }
        let meanDt = recentDtMs.isEmpty ? 0.0 : recentDtMs.reduce(0, +) / Double(recentDtMs.count)
        let fps = meanDt > 0.1 ? 1000.0 / meanDt : 0.0
        let variance = recentDtMs.isEmpty ? 0.0 : recentDtMs.reduce(0.0) { $0 + ($1 - meanDt) * ($1 - meanDt) } / Double(recentDtMs.count)
        return LiveStats(
            actualFPS: fps,
            jitterMs: sqrt(max(0.0, variance)),
            droppedFrames: droppedCount,
            currentISO: latestISO,
            currentExposureMs: latestExposureMs
        )
    }

    func snapshot() -> (frames: [CameraFrameRecord], summary: FrameRateSummary) {
        lock.lock()
        let copy = frames
        let tgt = targetFPS
        let drops = droppedCount
        let mono = monotonic
        lock.unlock()

        let count = copy.count
        guard count >= 2 else {
            let empty = FrameRateSummary(
                targetFPS: tgt, totalFrames: count, durationSec: 0, actualAvgFPS: 0,
                meanDtMs: 0, jitterStdMs: 0, maxDtMs: 0, droppedFrameCount: drops,
                droppedFrameRate: 0, isMonotonicPTS: mono, meanISO: 0,
                meanExposureDurationMs: 0, torchActiveRatio: 0
            )
            return (copy, empty)
        }

        let dur = max(1e-6, copy.last!.rawPTSSec - copy.first!.rawPTSSec)
        let avgFPS = Double(count - 1) / dur
        let dts = copy.dropFirst().map(\.dtMs).filter { $0 > 0 }
        let meanDt = dts.isEmpty ? 0.0 : dts.reduce(0, +) / Double(dts.count)
        let varDt = dts.isEmpty ? 0.0 : dts.reduce(0.0) { $0 + ($1 - meanDt) * ($1 - meanDt) } / Double(dts.count)
        let maxDt = dts.max() ?? 0.0
        let dropRate = Double(drops) / Double(max(1, count + drops))
        let meanISO = copy.reduce(0.0) { $0 + Double($1.iso) } / Double(count)
        let meanExpMs = (copy.reduce(0.0) { $0 + $1.exposureDurationSec } / Double(count)) * 1000.0
        let torchRatio = Double(copy.filter(\.isTorchActive).count) / Double(count)

        let summary = FrameRateSummary(
            targetFPS: tgt,
            totalFrames: count,
            durationSec: dur,
            actualAvgFPS: avgFPS,
            meanDtMs: meanDt,
            jitterStdMs: sqrt(max(0.0, varDt)),
            maxDtMs: maxDt,
            droppedFrameCount: drops,
            droppedFrameRate: dropRate,
            isMonotonicPTS: mono,
            meanISO: meanISO,
            meanExposureDurationMs: meanExpMs,
            torchActiveRatio: torchRatio
        )
        return (copy, summary)
    }

    private static func modeString(_ m: AVCaptureDevice.ExposureMode?) -> String {
        switch m {
        case .locked: return "locked"
        case .autoExpose: return "auto"
        case .continuousAutoExposure: return "continuous"
        case .custom: return "custom"
        default: return "unknown"
        }
    }

    private static func wbModeString(_ m: AVCaptureDevice.WhiteBalanceMode?) -> String {
        switch m {
        case .locked: return "locked"
        case .autoWhiteBalance: return "auto"
        case .continuousAutoWhiteBalance: return "continuous"
        default: return "unknown"
        }
    }

    private static func focusModeString(_ m: AVCaptureDevice.FocusMode?) -> String {
        switch m {
        case .locked: return "locked"
        case .autoFocus: return "auto"
        case .continuousAutoFocus: return "continuous"
        default: return "unknown"
        }
    }
}
