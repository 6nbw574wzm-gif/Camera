import Foundation
import UIKit
import Combine

/// Phase 6.2 低功耗热守护配置：
/// - 相机与闪光灯严格保持原始成熟商业框架规格（720p · 30fps · Torch 1.0 · 5fps PulseAmplifier）
/// - Metal 3D 血管层默认锁定 30fps（与 30Hz PPG 严格同频）与 1.5x 分辨率上限；
///   配合轻量 8x12 红细胞网格支持 220 颗致密红细胞簇，零额外发热
struct ThermalRenderProfile: Equatable, Sendable {
    let preferredFPS: Int
    let maxContentScale: CGFloat   // MTKView.contentScaleFactor 绝对上限 (1.5 / 1.25 / 1.0)
    let rbcInstanceCount: Int      // 活跃 3D 红细胞实例数 (220 / 150 / 96)
    let badgeText: String

    static let full = ThermalRenderProfile(
        preferredFPS: 30,
        maxContentScale: 1.5,
        rbcInstanceCount: 220,
        badgeText: "30fps · 1.5x"
    )

    static let throttled = ThermalRenderProfile(
        preferredFPS: 24,
        maxContentScale: 1.25,
        rbcInstanceCount: 150,
        badgeText: "24fps · 1.25x"
    )

    static let critical = ThermalRenderProfile(
        preferredFPS: 20,
        maxContentScale: 1.0,
        rbcInstanceCount: 96,
        badgeText: "20fps · 1.0x"
    )

    static func forThermalState(_ state: ProcessInfo.ThermalState) -> ThermalRenderProfile {
        switch state {
        case .nominal, .fair:
            return .full
        case .serious:
            return .throttled
        case .critical:
            return .critical
        @unknown default:
            return .throttled
        }
    }
}

/// 系统热状态实时守护器
@MainActor
final class ThermalGuard: ObservableObject {

    @Published private(set) var thermalState: ProcessInfo.ThermalState
    @Published private(set) var profile: ThermalRenderProfile

    #if DEBUG
    @Published var debugOverrideState: ProcessInfo.ThermalState? = nil {
        didSet { refreshProfile() }
    }
    #endif

    private var observer: NSObjectProtocol?

    init() {
        let initial = ProcessInfo.processInfo.thermalState
        self.thermalState = initial
        self.profile = ThermalRenderProfile.forThermalState(initial)

        observer = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.thermalState = ProcessInfo.processInfo.thermalState
                self.refreshProfile()
            }
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var effectiveState: ProcessInfo.ThermalState {
        #if DEBUG
        return debugOverrideState ?? thermalState
        #else
        return thermalState
        #endif
    }

    var stateLabel: String {
        switch effectiveState {
        case .nominal:  return "Nominal"
        case .fair:     return "Fair"
        case .serious:  return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    private func refreshProfile() {
        let next = ThermalRenderProfile.forThermalState(effectiveState)
        if next != profile {
            profile = next
        }
    }
}
