import Foundation
import UIKit
import Compression
import CryptoKit
import zlib

/// Phase 7A 版本化压缩归档器：
/// - 统一封装 Schema 版本、算法版本、采集部位（指尖）、时钟锚点、60/30fps 全量相机帧、CoreMotion 与热/GPU 遥测
/// - 输出标准 RFC 1952 `.json.gz` 文件（Python gzip.open 原生可读）+ SHA-256 校验和

struct Phase7BAnalysisResult: Codable, Sendable {
    let optimalWindow: PPGSignalResampler.QualityWindowResult
    let variability: PPGVariabilityAnalyzer.VariabilityResult
    let morphology: PPGDerivativeMorphologyAnalyzer.DerivativeMorphologyResult

    enum CodingKeys: String, CodingKey {
        case optimalWindow = "optimal_window"
        case variability
        case morphology
    }
}

enum Phase7ADiagnosticArchive {

    static let schemaVersion = "phase7b.v1"
    static let algorithmVersion = "phase7b-dualtrack-30hz"
    static let defaultMeasurementSite = "fingertip"
    static let supportedSites = ["fingertip"]

    struct Payload: Codable, Sendable {
        let schemaVersion: String
        let algorithmVersion: String
        let createdISO8601: String
        let deviceModel: String
        let iosVersion: String
        let measurementSite: String
        let supportedSites: [String]
        let targetFPS: Int
        let trialIndex: Int
        let preScanThermalState: String
        let postScanThermalState: String
        let cooldownSecondsSinceLastScan: Double?
        let legacyBPM: Double?
        let legacyHRV: Double?
        let legacyNSQI: Double
        let legacySNR: Double
        let clockAnchor: DiagnosticClockSynchronizer.ClockAnchor
        let frameRateSummary: CameraDiagnosticsRecorder.FrameRateSummary
        let motionSummary: MotionDiagnosticsRecorder.MotionSummary
        let gpuTimingSummary: SystemTelemetryMonitor.GPUTimingSummary
        let cameraFrames: [CameraDiagnosticsRecorder.CameraFrameRecord]
        let imuSamples: [MotionDiagnosticsRecorder.MotionSample]
        let telemetrySamples: [SystemTelemetryMonitor.TelemetrySample]
        let phase7bAnalysis: Phase7BAnalysisResult?

        enum CodingKeys: String, CodingKey {
            case schemaVersion = "schema_version"
            case algorithmVersion = "algorithm_version"
            case createdISO8601 = "created_iso8601"
            case deviceModel = "device_model"
            case iosVersion = "ios_version"
            case measurementSite = "measurement_site"
            case supportedSites = "supported_sites"
            case targetFPS = "target_fps"
            case trialIndex = "trial_index"
            case preScanThermalState = "pre_scan_thermal_state"
            case postScanThermalState = "post_scan_thermal_state"
            case cooldownSecondsSinceLastScan = "cooldown_seconds_since_last_scan"
            case legacyBPM = "legacy_bpm"
            case legacyHRV = "legacy_hrv"
            case legacyNSQI = "legacy_nsqi"
            case legacySNR = "legacy_snr"
            case clockAnchor = "clock_anchor"
            case frameRateSummary = "frame_rate_summary"
            case motionSummary = "motion_summary"
            case gpuTimingSummary = "gpu_timing_summary"
            case cameraFrames = "camera_frames"
            case imuSamples = "imu_samples"
            case telemetrySamples = "telemetry_samples"
            case phase7bAnalysis = "phase7b_analysis"
        }
    }

    struct SavedArchive: Sendable {
        let fileURL: URL
        let sha256Hex: String
        let compressedBytes: Int
    }

    static func saveCompressedArchive(_ payload: Payload) -> SavedArchive? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let rawJSON = try? encoder.encode(payload),
              let gzipData = gzipCompress(rawJSON) else {
            return nil
        }

        let digest = SHA256.hash(data: gzipData)
        let shaHex = digest.map { String(format: "%02x", $0) }.joined()

        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        let stamp = df.string(from: Date())
        let filename = "phase7a_\(payload.deviceModel)_\(payload.targetFPS)fps_t\(payload.trialIndex)_\(stamp).json.gz"
            .replacingOccurrences(of: ",", with: "_")
            .replacingOccurrences(of: " ", with: "_")

        let dir = FileManager.default.temporaryDirectory
        let fileURL = dir.appendingPathComponent(filename)
        do {
            try gzipData.write(to: fileURL, options: .atomic)
            let shaURL = dir.appendingPathComponent(filename + ".sha256")
            try? "\(shaHex)  \(filename)\n".write(to: shaURL, atomically: true, encoding: .utf8)
            return SavedArchive(fileURL: fileURL, sha256Hex: shaHex, compressedBytes: gzipData.count)
        } catch {
            return nil
        }
    }

    static func hardwareDeviceModel() -> String {
        var sysinfo = utsname()
        uname(&sysinfo)
        return withUnsafePointer(to: &sysinfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(validatingUTF8: $0) ?? UIDevice.current.model
            }
        }
    }

    /// 标准 RFC 1952 GZIP 封装（使用 zlib deflate + CRC32 + ISIZE）
    private static func gzipCompress(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        var stream = z_stream()
        let status = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            MAX_WBITS + 16, // +16 启用标准 GZIP 头尾
            MAX_MEM_LEVEL,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard status == Z_OK else { return nil }
        defer { deflateEnd(&stream) }

        var output = Data(count: max(1024, data.count / 2))
        var result = Z_OK
        data.withUnsafeBytes { srcPtr in
            guard let srcBase = srcPtr.bindMemory(to: Bytef.self).baseAddress else { return }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: srcBase)
            stream.avail_in = uInt(data.count)

            repeat {
                if Int(stream.total_out) >= output.count {
                    output.count += max(16384, data.count / 4)
                }
                let outCount = output.count
                output.withUnsafeMutableBytes { dstPtr in
                    guard let dstBase = dstPtr.bindMemory(to: Bytef.self).baseAddress else { return }
                    stream.next_out = dstBase.advanced(by: Int(stream.total_out))
                    stream.avail_out = uInt(outCount - Int(stream.total_out))
                    result = deflate(&stream, Z_FINISH)
                }
            } while result == Z_OK
        }

        guard result == Z_STREAM_END else { return nil }
        output.count = Int(stream.total_out)
        return output
    }
}
