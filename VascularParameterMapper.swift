import Foundation

/// 负责将 CoreML 收敛后的 vascular_age 严格映射为“视觉美学风格参数”
/// 合规红线：
/// - 绝不把 vascular_age 解释为真实血管壁厚度或斑块堵塞
/// - 模型收敛前死守中性基准态（Tier 2 · Balanced），防止画面跳变
/// - 面向 60+ 欧美用户优先使用 ageGap = vascularAge - chronologicalAge 做相对正向映射
struct VascularParameterMapper: Sendable {

    struct VisualMapping: Sendable, Equatable {
        let tier: VascularVisualTier
        let normalizedTier: Float
        let wallRoughness: Float
        let bulgeAmplitude: Float
        let vesselCurvature: Float
        let ageGap: Double?
    }

    /// 中性基准态（收敛前锁定）
    static let neutralBaseline = VisualMapping(
        tier: .balanced,
        normalizedTier: VascularVisualTier.balanced.normalizedTier,
        wallRoughness: VascularVisualTier.balanced.wallRoughness,
        bulgeAmplitude: VascularVisualTier.balanced.bulgeAmplitude,
        vesselCurvature: VascularVisualTier.balanced.curvature,
        ageGap: nil
    )

    /// 将稳定收敛后的血管年龄映射为连续视觉参数
    func map(
        vascularAge: Double?,
        chronologicalAge: Int?,
        isConverged: Bool
    ) -> VisualMapping {
        guard isConverged, let vAge = vascularAge, vAge.isFinite else {
            return Self.neutralBaseline
        }

        let continuousTier: Float
        let computedGap: Double?

        if let userAge = chronologicalAge, userAge >= 18 && userAge <= 105 {
            // 相对映射：-10 岁（显著优于同龄）-> 0.0 (Tier 1)；+12 岁 -> 1.0 (Tier 4)
            let gap = vAge - Double(userAge)
            computedGap = gap
            let norm = (gap + 10.0) / 22.0
            continuousTier = Float(min(1.0, max(0.0, norm)))
        } else {
            // 无用户真实年龄时回退绝对映射：28 岁 -> 0.0；78 岁 -> 1.0
            computedGap = nil
            let norm = (vAge - 28.0) / 50.0
            continuousTier = Float(min(1.0, max(0.0, norm)))
        }

        let discreteTier: VascularVisualTier
        if continuousTier < 0.25 {
            discreteTier = .youthful
        } else if continuousTier < 0.52 {
            discreteTier = .balanced
        } else if continuousTier < 0.78 {
            discreteTier = .firm
        } else {
            discreteTier = .stiff
        }

        // 在 4 档边界间连续插值，配合 Metal 端平滑演化（2~3 秒过渡）
        let roughness = lerp(0.10, 0.95, continuousTier)
        let bulge     = lerp(1.00, 0.28, continuousTier)
        let curvature = lerp(0.15, 0.95, continuousTier)

        return VisualMapping(
            tier: discreteTier,
            normalizedTier: continuousTier,
            wallRoughness: roughness,
            bulgeAmplitude: bulge,
            vesselCurvature: curvature,
            ageGap: computedGap
        )
    }

    private func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
        a + (b - a) * min(max(t, 0.0), 1.0)
    }
}
