import Foundation
import Darwin

/// Phase 7A 热状态、CPU、内存与 Metal GPU/CPU 渲染耗时监控器
/// - 严格校验 Metal GPU 时间戳有效性，无效时显式标记 unavailable 并使用 CPU 编码耗时代理
final class SystemTelemetryMonitor: @unchecked Sendable {

    static let shared = SystemTelemetryMonitor()

    struct TelemetrySample: Codable, Sendable {
        let relativeTimeSec: Double
        let thermalState: String
        let cpuUsagePercent: Double
        let memoryFootprintMB: Double

        enum CodingKeys: String, CodingKey {
            case relativeTimeSec = "relative_time_sec"
            case thermalState = "thermal_state"
            case cpuUsagePercent = "cpu_usage_percent"
            case memoryFootprintMB = "memory_footprint_mb"
        }
    }

    struct GPUTimingSummary: Codable, Sendable {
        let gpuTimestampStatus: String      // "available" | "unavailable"
        let validGPUTimestampCount: Int
        let totalRenderFrameCount: Int
        let meanGPUDurationMs: Double?
        let p95GPUDurationMs: Double?
        let meanCPUEncodeMs: Double
        let meanRenderIntervalMs: Double

        enum CodingKeys: String, CodingKey {
            case gpuTimestampStatus = "gpu_timestamp_status"
            case validGPUTimestampCount = "valid_gpu_timestamp_count"
            case totalRenderFrameCount = "total_render_frame_count"
            case meanGPUDurationMs = "mean_gpu_duration_ms"
            case p95GPUDurationMs = "p95_gpu_duration_ms"
            case meanCPUEncodeMs = "mean_cpu_encode_ms"
            case meanRenderIntervalMs = "mean_render_interval_ms"
        }
    }

    private let lock = NSLock()
    private var timer: DispatchSourceTimer?
    private let timerQueue = DispatchQueue(label: "com.heartbeatlens.phase7a.telemetry", qos: .utility)

    private var samples: [TelemetrySample] = []
    private var gpuDurationsMs: [Double] = []
    private var cpuEncodeDurationsMs: [Double] = []
    private var renderIntervalsMs: [Double] = []
    private var totalRenderFrames: Int = 0
    private var isRecording: Bool = false
    private weak var clockSync: DiagnosticClockSynchronizer?

    func start(clockSync: DiagnosticClockSynchronizer) {
        stop()
        self.clockSync = clockSync

        lock.lock()
        samples.removeAll(keepingCapacity: true)
        gpuDurationsMs.removeAll(keepingCapacity: true)
        cpuEncodeDurationsMs.removeAll(keepingCapacity: true)
        renderIntervalsMs.removeAll(keepingCapacity: true)
        totalRenderFrames = 0
        isRecording = true
        lock.unlock()

        captureSystemSample()

        let t = DispatchSource.makeTimerSource(queue: timerQueue)
        t.schedule(deadline: .now() + 1.0, repeating: 1.0)
        t.setEventHandler { [weak self] in
            self?.captureSystemSample()
        }
        t.resume()
        timer = t
    }

    func stop() {
        timer?.cancel()
        timer = nil
        lock.lock()
        isRecording = false
        lock.unlock()
    }

    /// 由 ProceduralVascularRenderer 回调写入（严格校验 gpuStartTime / gpuEndTime 有效性）
    func recordRenderFrame(
        cpuEncodeMs: Double,
        renderIntervalMs: Double,
        gpuStartTime: Double,
        gpuEndTime: Double
    ) {
        lock.lock()
        defer { lock.unlock() }
        guard isRecording else { return }
        totalRenderFrames += 1
        if cpuEncodeMs.isFinite && cpuEncodeMs >= 0 {
            cpuEncodeDurationsMs.append(cpuEncodeMs)
        }
        if renderIntervalMs.isFinite && renderIntervalMs > 0 {
            renderIntervalsMs.append(renderIntervalMs)
        }
        if gpuStartTime.isFinite && gpuEndTime.isFinite && gpuStartTime > 0 && gpuEndTime > gpuStartTime {
            let gpuMs = (gpuEndTime - gpuStartTime) * 1000.0
            if gpuMs < 500.0 {
                gpuDurationsMs.append(gpuMs)
            }
        }
    }

    func snapshot() -> (samples: [TelemetrySample], gpuSummary: GPUTimingSummary) {
        lock.lock()
        let sCopy = samples
        let gCopy = gpuDurationsMs.sorted()
        let cCopy = cpuEncodeDurationsMs
        let iCopy = renderIntervalsMs
        let totalF = totalRenderFrames
        lock.unlock()

        let gpuAvailable = !gCopy.isEmpty
        let meanGPU: Double? = gpuAvailable ? (gCopy.reduce(0, +) / Double(gCopy.count)) : nil
        let p95GPU: Double? = gpuAvailable ? gCopy[min(gCopy.count - 1, Int(Double(gCopy.count) * 0.95))] : nil
        let meanCPU = cCopy.isEmpty ? 0.0 : (cCopy.reduce(0, +) / Double(cCopy.count))
        let meanInt = iCopy.isEmpty ? 0.0 : (iCopy.reduce(0, +) / Double(iCopy.count))

        let summary = GPUTimingSummary(
            gpuTimestampStatus: gpuAvailable ? "available" : "unavailable",
            validGPUTimestampCount: gCopy.count,
            totalRenderFrameCount: totalF,
            meanGPUDurationMs: meanGPU,
            p95GPUDurationMs: p95GPU,
            meanCPUEncodeMs: meanCPU,
            meanRenderIntervalMs: meanInt
        )
        return (sCopy, summary)
    }

    static func thermalStateString(_ state: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    private func captureSystemSample() {
        let rel = clockSync?.currentRelativeUptime() ?? 0.0
        let sample = TelemetrySample(
            relativeTimeSec: rel,
            thermalState: Self.thermalStateString(),
            cpuUsagePercent: Self.processCPUUsagePercent(),
            memoryFootprintMB: Self.processMemoryFootprintMB()
        )
        lock.lock()
        if isRecording {
            samples.append(sample)
        }
        lock.unlock()
    }

    private static func processCPUUsagePercent() -> Double {
        var threadsList: thread_act_array_t?
        var threadsCount = mach_msg_type_number_t(0)
        let kr = task_threads(mach_task_self_, &threadsList, &threadsCount)
        guard kr == KERN_SUCCESS, let threads = threadsList else { return 0.0 }
        defer {
            let size = vm_size_t(MemoryLayout<thread_t>.stride * Int(threadsCount))
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: threads), size)
        }

        var totalCPU: Double = 0.0
        for i in 0..<Int(threadsCount) {
            var info = thread_basic_info()
            var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info_data_t>.stride / MemoryLayout<integer_t>.stride)
            let res = withUnsafeMutablePointer(to: &info) { ptr in
                ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                    thread_info(threads[i], thread_flavor_t(THREAD_BASIC_INFO), intPtr, &count)
                }
            }
            if res == KERN_SUCCESS && (info.flags & TH_FLAGS_IDLE) == 0 {
                totalCPU += Double(info.cpu_usage) / Double(TH_USAGE_SCALE) * 100.0
            }
        }
        return totalCPU
    }

    private static func processMemoryFootprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.stride / MemoryLayout<natural_t>.stride)
        let kr = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPtr, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0.0 }
        return Double(info.phys_footprint) / (1024.0 * 1024.0)
    }
}
