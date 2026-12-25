import SwiftUI
import QuartzCore

// MARK: - Continuous Proportional LCD Layout Solver (Zero Hardcoded Device Branches)

private struct HBLCardioLCDLayout {
    let width: CGFloat
    let height: CGFloat
    let outerVerticalPadding: CGFloat
    let horizontalPadding: CGFloat
    let headerHeight: CGFloat
    let metricsHeight: CGFloat
    let waveRowHeight: CGFloat
    let footerHeight: CGFloat

    // Aligned two-column grid shared by Metrics & Footer (prevents BPM / `|` collision on all iPhones)
    let leftColumnWidth: CGFloat
    let rightColumnWidth: CGFloat
    let dividerPadding: CGFloat

    // Header sizing
    let headerTitleFont: CGFloat
    let segmentWidth: CGFloat
    let segmentHeight: CGFloat
    let segmentSpacing: CGFloat
    let progressPercentFont: CGFloat
    let progressPercentMinWidth: CGFloat

    // Metrics sizing
    let heartIconSize: CGFloat
    let bpmDigitFont: CGFloat
    let bpmUnitFont: CGFloat
    let signalBarWidth: CGFloat
    let signalBarSpacing: CGFloat
    let signalBarBaseHeight: CGFloat
    let signalBarStepHeight: CGFloat
    let signalDigitFont: CGFloat
    let signalLabelFont: CGFloat

    // Waveforms sizing
    let waveLabelWidth: CGFloat
    let waveTitleFont: CGFloat
    let waveSubtitleFont: CGFloat
    let waveRowVerticalPad: CGFloat

    // Footer sizing
    let footerFont: CGFloat

    // Standby sizing
    let standbyScale: CGFloat

    init(size: CGSize) {
        let w = max(240, size.width)
        let h = max(220, size.height)
        self.width = w
        self.height = h

        let vPad = max(3.0, min(7.0, h * 0.016))
        let hPad = max(9.0, min(14.0, w * 0.034))
        self.outerVerticalPadding = vPad
        self.horizontalPadding = hPad

        // 3 horizontal hairline rules (1pt each)
        let availH = max(180.0, h - vPad * 2.0 - 3.0)
        let hdrH = max(27.0, min(38.0, availH * 0.092))
        let ftrH = max(26.0, min(36.0, availH * 0.088))
        let metH = max(62.0, min(92.0, availH * 0.228))
        let wavesH = max(110.0, availH - hdrH - ftrH - metH)

        self.headerHeight = hdrH
        self.metricsHeight = metH
        self.waveRowHeight = wavesH / 3.0
        self.footerHeight = ftrH

        // Shared 54% / 46% vertical axis for both Metrics & Footer dividers
        let usableW = max(180.0, w - 1.0)
        self.leftColumnWidth = floor(usableW * 0.54)
        self.rightColumnWidth = max(80.0, usableW - self.leftColumnWidth)
        self.dividerPadding = max(10.0, min(14.0, w * 0.034))

        // Header tokens (scaled continuously by width & headerHeight)
        let wScale = max(0.76, min(1.12, w / 355.0))
        self.headerTitleFont = max(12.5, min(17.0, min(15.5 * wScale, hdrH * 0.48)))
        self.segmentWidth = max(5.0, min(8.2, w * 0.021))
        self.segmentHeight = max(8.5, min(12.0, hdrH * 0.34))
        self.segmentSpacing = w < 310 ? 1.5 : 2.0
        self.progressPercentFont = max(10.5, min(13.5, min(12.5 * wScale, hdrH * 0.39)))
        self.progressPercentMinWidth = max(29.0, min(38.0, w * 0.10))

        // Metrics tokens: guaranteed clearance for 3-digit `188 BPM` & `100% SIGNAL` before the `|` divider
        let leftUsableW = max(90.0, self.leftColumnWidth - hPad - self.dividerPadding)
        let bpmMaxByWidth = leftUsableW / 3.22
        let bpmMaxByHeight = metH * 0.64
        let bpmFont = max(30.0, min(54.0, min(bpmMaxByWidth, bpmMaxByHeight)))
        self.bpmDigitFont = bpmFont
        self.bpmUnitFont = max(11.0, min(16.0, bpmFont * 0.30))
        self.heartIconSize = max(17.0, min(26.0, bpmFont * 0.47))

        let barW = max(3.6, min(5.8, w * 0.0145))
        let barSp = max(1.8, min(3.0, w * 0.0075))
        self.signalBarWidth = barW
        self.signalBarSpacing = barSp
        self.signalBarBaseHeight = max(6.0, min(8.5, metH * 0.10))
        self.signalBarStepHeight = max(3.6, min(6.2, metH * 0.068))

        let barsTotalW = barW * 5.0 + barSp * 4.0 + max(6.0, w * 0.022)
        let rightUsableW = max(72.0, self.rightColumnWidth - hPad - self.dividerPadding - barsTotalW)
        let sigMaxByWidth = rightUsableW / 2.52
        let sigMaxByHeight = metH * 0.41
        let sigFont = max(20.0, min(34.0, min(sigMaxByWidth, sigMaxByHeight)))
        self.signalDigitFont = sigFont
        self.signalLabelFont = max(9.5, min(13.0, sigFont * 0.37))

        // Waveform row tokens
        self.waveLabelWidth = max(46.0, min(58.0, w * 0.152))
        self.waveTitleFont = max(14.0, min(18.0, min(16.5 * wScale, self.waveRowHeight * 0.28)))
        self.waveSubtitleFont = max(7.5, min(9.2, min(8.6 * wScale, self.waveRowHeight * 0.145)))
        self.waveRowVerticalPad = max(2.5, min(5.0, self.waveRowHeight * 0.065))

        // Footer tokens
        self.footerFont = max(10.5, min(13.5, min(12.8 * wScale, ftrH * 0.41)))

        // Unlit standby scale
        self.standbyScale = max(0.76, min(1.08, min(w / 355.0, h / 385.0)))
    }
}

/// Recessed monochrome LCD with realistic backlit / unlit standby power states.
/// - Fully continuous multi-iPhone adaptive layout (Display Zoom 320pt -> iPhone SE -> 16 Pro Max).
/// - Guarantees generous breathing room around the central `|` divider even for `188 BPM` and `100% SIGNAL`.
struct CardioLCDView: View {
    let fingerPresent: Bool
    let bpm: Double?
    let signalQuality: Double
    let ppg: [Float]
    let ppgTimestamps: [TimeInterval]
    let ecg: [Float]
    let abp: [Float]
    let inferenceStatus: String
    var progress: Double = 0.0
    var statusHint: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var standbyPulse = false

    private let ink = Color(red: 0.025, green: 0.085, blue: 0.035)
    private let grid = Color(red: 0.20, green: 0.29, blue: 0.18)
    private let paper = Color(red: 0.74, green: 0.80, blue: 0.67)

    private let unlitTop = Color(red: 0.105, green: 0.122, blue: 0.108)
    private let unlitMid = Color(red: 0.075, green: 0.088, blue: 0.078)
    private let unlitBottom = Color(red: 0.058, green: 0.070, blue: 0.062)
    private let unlitInk = Color(red: 0.74, green: 0.82, blue: 0.72)

    private var clampedProgress: Double {
        guard progress.isFinite else { return 0.0 }
        return min(1.0, max(0.0, progress))
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = HBLCardioLCDLayout(size: proxy.size)

            ZStack {
                if fingerPresent {
                    litMonitorContent(layout: layout)
                        .transition(.opacity)
                } else {
                    unlitStandbyContent(layout: layout)
                        .transition(.opacity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background(
                LinearGradient(
                    colors: fingerPresent
                        ? [Color(red: 0.82, green: 0.87, blue: 0.75), paper, Color(red: 0.73, green: 0.81, blue: 0.67)]
                        : [unlitTop, unlitMid, unlitBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                Canvas { context, size in
                    var scanlines = Path()
                    stride(from: CGFloat(1), through: size.height, by: 2.6).forEach { y in
                        scanlines.move(to: CGPoint(x: 0, y: y))
                        scanlines.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(
                        scanlines,
                        with: .color(fingerPresent ? ink.opacity(0.035) : Color.black.opacity(0.18)),
                        lineWidth: 0.45
                    )
                    var pixels = Path()
                    stride(from: CGFloat(2), through: size.width, by: 3.2).forEach { x in
                        stride(from: CGFloat(2), through: size.height, by: 3.2).forEach { y in
                            pixels.addEllipse(in: CGRect(x: x, y: y, width: 0.55, height: 0.55))
                        }
                    }
                    context.fill(pixels, with: .color(fingerPresent ? ink.opacity(0.025) : Color.white.opacity(0.015)))
                }
                .allowsHitTesting(false)

                if !fingerPresent {
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.065), location: 0.00),
                            .init(color: .white.opacity(0.015), location: 0.36),
                            .init(color: .clear, location: 0.42),
                            .init(color: .clear, location: 1.00)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .allowsHitTesting(false)
                }

                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.black.opacity(0.86), lineWidth: 2)
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.white.opacity(fingerPresent ? 0.42 : 0.12), lineWidth: 0.8)
                    .padding(3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
            .animation(.easeInOut(duration: 0.24), value: fingerPresent)
        }
        .onAppear {
            startStandbyPulseIfNeeded()
        }
        .onChange(of: fingerPresent) { _, lit in
            if !lit {
                startStandbyPulseIfNeeded()
            } else {
                standbyPulse = false
            }
        }
    }

    private func startStandbyPulseIfNeeded() {
        guard !fingerPresent, !reduceMotion else {
            standbyPulse = false
            return
        }
        standbyPulse = false
        withAnimation(.easeInOut(duration: 1.45).repeatForever(autoreverses: true)) {
            standbyPulse = true
        }
    }

    // MARK: - Unlit Standby LCD (Continuously Scaled)

    private func unlitStandbyContent(layout: HBLCardioLCDLayout) -> some View {
        let s = layout.standbyScale

        return VStack(spacing: max(10, 18 * s)) {
            Spacer(minLength: 6)

            wideCameraGuidanceIcon(scale: s)

            VStack(spacing: max(4, 7 * s)) {
                Text(AppStrings.Scan.wideCameraGuideTitle)
                    .font(.system(size: max(14.5, 17.5 * s), weight: .bold, design: .rounded))
                    .foregroundStyle(unlitInk.opacity(0.94))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.80)

                Text(AppStrings.Scan.wideCameraGuideSubtitle)
                    .font(.system(size: max(12, 14 * s), weight: .medium, design: .rounded))
                    .foregroundStyle(unlitInk.opacity(0.60))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.80)
            }
            .padding(.horizontal, max(16, 22 * s))

            Spacer(minLength: 6)

            HStack(spacing: max(3, 4 * s)) {
                ForEach(0..<10, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(unlitInk.opacity(0.11))
                        .frame(width: max(10, 14 * s), height: 4)
                }
            }
            .padding(.bottom, max(10, 14 * s))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func wideCameraGuidanceIcon(scale s: CGFloat) -> some View {
        let boxSize: CGFloat = max(72, min(104, 98 * s))
        let lensSize: CGFloat = boxSize * 0.345
        let smallLens: CGFloat = boxSize * 0.250

        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.94, green: 0.42, blue: 0.36).opacity(standbyPulse ? 0.34 : 0.18),
                            Color(red: 0.94, green: 0.42, blue: 0.36).opacity(0.06),
                            .clear
                        ],
                        center: .center,
                        startRadius: 4,
                        endRadius: boxSize * 0.68
                    )
                )
                .frame(width: boxSize * 1.38, height: boxSize * 1.38)
                .scaleEffect(standbyPulse ? 1.07 : 0.96)

            RoundedRectangle(cornerRadius: boxSize * 0.24, style: .continuous)
                .fill(Color.black.opacity(0.45))
                .frame(width: boxSize, height: boxSize)
                .overlay(
                    RoundedRectangle(cornerRadius: boxSize * 0.24, style: .continuous)
                        .stroke(unlitInk.opacity(0.24), lineWidth: 1.2)
                )

            Circle()
                .stroke(unlitInk.opacity(0.22), lineWidth: 1.2)
                .frame(width: smallLens, height: smallLens)
                .offset(x: -boxSize * 0.21, y: boxSize * 0.21)

            Circle()
                .stroke(unlitInk.opacity(0.22), lineWidth: 1.2)
                .frame(width: smallLens, height: smallLens)
                .offset(x: boxSize * 0.21, y: 0)

            Circle()
                .fill(Color(red: 0.98, green: 0.80, blue: 0.44).opacity(0.78))
                .frame(width: max(6, 8 * s), height: max(6, 8 * s))
                .offset(x: boxSize * 0.21, y: -boxSize * 0.25)

            ZStack {
                Circle()
                    .fill(Color(red: 0.94, green: 0.36, blue: 0.36).opacity(standbyPulse ? 0.30 : 0.18))
                    .frame(width: lensSize * 1.32, height: lensSize * 1.32)
                Circle()
                    .stroke(Color(red: 0.96, green: 0.44, blue: 0.40), lineWidth: 1.9)
                    .frame(width: lensSize, height: lensSize)
                Image(systemName: "camera.aperture")
                    .font(.system(size: lensSize * 0.50, weight: .semibold))
                    .foregroundStyle(Color(red: 0.98, green: 0.72, blue: 0.64))
            }
            .offset(x: -boxSize * 0.21, y: -boxSize * 0.21)

            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: boxSize * 0.25, weight: .medium))
                .foregroundStyle(unlitInk.opacity(0.94))
                .shadow(color: .black.opacity(0.65), radius: 4, y: 2)
                .offset(
                    x: -boxSize * 0.04 + (standbyPulse ? -2 : 1),
                    y: -boxSize * 0.02 + (standbyPulse ? -2 : 1)
                )
        }
        .accessibilityHidden(true)
    }

    // MARK: - Lit Active LCD (Continuous Precision Grid)

    private func litMonitorContent(layout: HBLCardioLCDLayout) -> some View {
        VStack(spacing: 0) {
            header(layout: layout)
            rule
            metrics(layout: layout)
            rule
            VStack(spacing: 0) {
                waveformRow(
                    title: "PPG",
                    subtitle: "OPTICAL\nPULSE",
                    layout: layout,
                    values: ppg,
                    timestamps: ppgTimestamps,
                    live: true,
                    range: 0...1,
                    showBottomDivider: true
                )
                waveformRow(
                    title: "ECG",
                    subtitle: "AI-EST.",
                    layout: layout,
                    values: ecg,
                    timestamps: [],
                    live: false,
                    range: nil,
                    showBottomDivider: true
                )
                waveformRow(
                    title: "ABP",
                    subtitle: "AI-EST.",
                    layout: layout,
                    values: abp,
                    timestamps: [],
                    live: false,
                    range: nil,
                    showBottomDivider: false
                )
            }
            rule
            footer(layout: layout)
        }
        .padding(.vertical, layout.outerVerticalPadding)
    }

    // MARK: - 1. Header (`CARDIO MONITOR` + 10-Segment Bar + `%`)

    private func header(layout: HBLCardioLCDLayout) -> some View {
        let pct = Int((clampedProgress * 100.0).rounded())
        let totalSegments = 10
        let litSegments = Int((clampedProgress * Double(totalSegments)).rounded(.down))

        return HStack(spacing: 6) {
            Text("CARDIO MONITOR")
                .font(.system(size: layout.headerTitleFont, weight: .black, design: .monospaced))
                .tracking(-0.6)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer(minLength: 4)

            HStack(spacing: max(4, layout.horizontalPadding * 0.45)) {
                HStack(spacing: layout.segmentSpacing) {
                    ForEach(0..<totalSegments, id: \.self) { idx in
                        let isFilled = idx < litSegments || (clampedProgress > 0.02 && idx == 0)
                        RoundedRectangle(cornerRadius: 1.0)
                            .fill(isFilled ? ink : ink.opacity(0.16))
                            .frame(width: layout.segmentWidth, height: layout.segmentHeight)
                    }
                }
                .padding(.horizontal, 3)
                .padding(.vertical, 2.5)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(ink.opacity(0.85), lineWidth: 1.15)
                )
                .animation(.easeOut(duration: 0.20), value: litSegments)

                Text("\(pct)%")
                    .font(.system(size: layout.progressPercentFont, weight: .black, design: .monospaced))
                    .monospacedDigit()
                    .lineLimit(1)
                    .frame(minWidth: layout.progressPercentMinWidth, alignment: .trailing)
            }
            .fixedSize(horizontal: true, vertical: false)
            .environment(\.layoutDirection, .leftToRight)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, layout.horizontalPadding)
        .frame(height: layout.headerHeight)
    }

    private var rule: some View {
        Rectangle().fill(ink.opacity(0.78)).frame(height: 1)
    }

    // MARK: - 2. Metrics Row (`♥ 79 BPM  |  ▄▆█ 66% SIGNAL`) — Zero Divider Collision Across All iPhones

    private func metrics(layout: HBLCardioLCDLayout) -> some View {
        let bpmValue = bpm.flatMap { value -> Int? in
            guard value.isFinite else { return nil }
            return Int(min(240, max(25, value)).rounded())
        }
        let signalRatio: Double = signalQuality.isFinite ? min(1, max(0, signalQuality)) : 0
        let signalPercent: Int? = signalQuality.isFinite ? Int((signalRatio * 100).rounded()) : nil
        let litBars = signalPercent == nil ? 0 : max(1, min(5, Int(ceil(signalRatio * 5.0))))
        let heartBaselineOffset = max(2.0, layout.bpmDigitFont * 0.08)

        return HStack(spacing: 0) {
            // Left Cell (54%): Heart + BPM Digits + BPM Unit with guaranteed breathing gap before `|`
            HStack(alignment: .lastTextBaseline, spacing: max(4, layout.bpmDigitFont * 0.11)) {
                Image(systemName: "heart.fill")
                    .font(.system(size: layout.heartIconSize))
                    .foregroundStyle(ink)
                    .alignmentGuide(.lastTextBaseline) { d in d[.bottom] - heartBaselineOffset }

                Text(bpmValue.map(String.init) ?? "—")
                    .font(.system(size: layout.bpmDigitFont, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.28), value: bpmValue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)

                Text("BPM")
                    .font(.system(size: layout.bpmUnitFont, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.leading, layout.horizontalPadding)
            .padding(.trailing, layout.dividerPadding)
            .frame(width: layout.leftColumnWidth, height: layout.metricsHeight, alignment: .center)

            // Crisp Centered Vertical Divider
            Rectangle()
                .fill(ink.opacity(0.75))
                .frame(width: 1, height: layout.metricsHeight * 0.76)

            // Right Cell (46%): 5 Signal Bars + `%` / `SIGNAL` with guaranteed breathing gap after `|`
            HStack(alignment: .center, spacing: max(6, layout.width * 0.022)) {
                HStack(alignment: .bottom, spacing: layout.signalBarSpacing) {
                    ForEach(0..<5, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(index < litBars ? ink : ink.opacity(0.20))
                            .frame(
                                width: layout.signalBarWidth,
                                height: layout.signalBarBaseHeight + CGFloat(index) * layout.signalBarStepHeight
                            )
                    }
                }
                .fixedSize(horizontal: true, vertical: false)

                VStack(alignment: .leading, spacing: -1) {
                    Text(signalPercent.map { "\($0)%" } ?? "—")
                        .font(.system(size: layout.signalDigitFont, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                    Text("SIGNAL")
                        .font(.system(size: layout.signalLabelFont, weight: .bold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.leading, layout.dividerPadding)
            .padding(.trailing, layout.horizontalPadding)
            .frame(width: layout.rightColumnWidth, height: layout.metricsHeight, alignment: .center)
        }
        .foregroundStyle(ink)
        .frame(height: layout.metricsHeight)
    }

    // MARK: - 3. Waveform Rows (Exact 1/3 Vertical Division, Zero Double-Rule Seam)

    private func waveformRow(
        title: String,
        subtitle: String,
        layout: HBLCardioLCDLayout,
        values: [Float],
        timestamps: [TimeInterval],
        live: Bool,
        range: ClosedRange<Float>?,
        showBottomDivider: Bool
    ) -> some View {
        let traceHeight = max(32.0, layout.waveRowHeight - layout.waveRowVerticalPad * 2.0)

        return HStack(spacing: max(5, layout.horizontalPadding * 0.55)) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: layout.waveTitleFont, weight: .black, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(subtitle)
                    .font(.system(size: layout.waveSubtitleFont, weight: .bold, design: .monospaced))
                    .lineSpacing(-1)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(ink)
            .frame(width: layout.waveLabelWidth, alignment: .leading)

            LCDWaveform(values: values, timestamps: timestamps, isLive: live, fixedRange: range, ink: ink, grid: grid)
                .frame(maxWidth: .infinity)
                .frame(height: traceHeight)
        }
        .padding(.horizontal, layout.horizontalPadding)
        .frame(height: layout.waveRowHeight)
        .overlay(alignment: .bottom) {
            if showBottomDivider {
                Rectangle().fill(ink.opacity(0.68)).frame(height: 0.8)
            }
        }
    }

    // MARK: - 4. Footer (`PPG → ECG → ABP  |  AI-EST.`) — Vertically Aligned With Metrics Divider

    private func footer(layout: HBLCardioLCDLayout) -> some View {
        let hasActionableHint = (statusHint?.isEmpty == false)
        let rightLabel = hasActionableHint ? statusHint!.uppercased() : "AI-EST."

        return HStack(spacing: 0) {
            HStack {
                Text("PPG → ECG → ABP")
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Spacer(minLength: 0)
            }
            .padding(.leading, layout.horizontalPadding)
            .padding(.trailing, layout.dividerPadding)
            .frame(width: layout.leftColumnWidth, height: layout.footerHeight)

            Rectangle()
                .fill(ink.opacity(0.72))
                .frame(width: 1, height: layout.footerHeight * 0.62)

            HStack {
                Spacer(minLength: 0)
                if hasActionableHint {
                    Text(rightLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                        .foregroundStyle(paper)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(ink, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                } else {
                    Text(rightLabel)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            }
            .padding(.leading, layout.dividerPadding)
            .padding(.trailing, layout.horizontalPadding)
            .frame(width: layout.rightColumnWidth, height: layout.footerHeight)
        }
        .font(.system(size: layout.footerFont, weight: .heavy, design: .monospaced))
        .foregroundStyle(ink)
        .frame(height: layout.footerHeight)
    }
}

private struct LCDWaveform: View {
    let values: [Float]
    let timestamps: [TimeInterval]
    let isLive: Bool
    let fixedRange: ClosedRange<Float>?
    let ink: Color
    let grid: Color
    private let visibleSeconds: TimeInterval = 2.45

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isLive)) { _ in
            Canvas { context, size in
                var gridPath = Path()
                stride(from: CGFloat(0), through: size.width, by: 11).forEach { x in
                    gridPath.move(to: CGPoint(x: x, y: 0)); gridPath.addLine(to: CGPoint(x: x, y: size.height))
                }
                stride(from: CGFloat(0), through: size.height, by: 8).forEach { y in
                    gridPath.move(to: CGPoint(x: 0, y: y)); gridPath.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(gridPath, with: .color(grid.opacity(0.34)), lineWidth: 0.45)

                let baseline = size.height * 0.52
                guard values.count > 1 else {
                    var line = Path(); line.move(to: CGPoint(x: 0, y: baseline)); line.addLine(to: CGPoint(x: size.width, y: baseline))
                    context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 1.65, lineCap: .round))
                    return
                }

                let finite = values.filter(\.isFinite)
                guard finite.count > 1 else { return }
                let now = CACurrentMediaTime()
                let low: Float
                let high: Float
                if isLive, timestamps.count == values.count {
                    var visVals: [Float] = []
                    visVals.reserveCapacity(values.count)
                    for index in values.indices {
                        let age = now - timestamps[index]
                        if age >= 0, age <= visibleSeconds, values[index].isFinite {
                            visVals.append(values[index])
                        }
                    }
                    if visVals.count >= 12 {
                        let s = visVals.sorted()
                        let pLo = s[max(0, s.count / 30)]
                        let pHi = s[min(s.count - 1, s.count * 29 / 30)]
                        let mid = (pLo + pHi) * 0.5
                        let half = max(0.21, (pHi - pLo) * 0.58)
                        low = max(0.0, mid - half)
                        high = min(1.0, mid + half)
                    } else if let fixedRange {
                        low = fixedRange.lowerBound; high = fixedRange.upperBound
                    } else {
                        low = 0.0; high = 1.0
                    }
                } else if let fixedRange {
                    low = fixedRange.lowerBound; high = fixedRange.upperBound
                } else {
                    let sorted = finite.sorted()
                    low = sorted[max(0, sorted.count / 50)]
                    high = sorted[min(sorted.count - 1, sorted.count * 49 / 50)]
                }
                let span = max(0.0001, high - low)
                var path = Path()
                var hasPoint = false
                if isLive, timestamps.count == values.count {
                    var previousTimestamp: TimeInterval?
                    for index in values.indices {
                        let timestamp = timestamps[index]
                        let age = now - timestamp
                        guard age >= 0, age <= visibleSeconds, values[index].isFinite else { continue }
                        let x = size.width - CGFloat(age / visibleSeconds) * size.width
                        let normalized = min(1, max(0, (values[index] - low) / span))
                        let y = size.height - CGFloat(normalized) * (size.height - 8) - 4
                        let point = CGPoint(x: x, y: y)
                        if let previousTimestamp, timestamp - previousTimestamp > 0.24 {
                            path.move(to: point)
                        } else if !hasPoint {
                            path.move(to: point)
                        } else {
                            path.addLine(to: point)
                        }
                        previousTimestamp = timestamp
                        hasPoint = true
                    }
                    if !hasPoint {
                        path.move(to: CGPoint(x: 0, y: baseline))
                        path.addLine(to: CGPoint(x: size.width, y: baseline))
                    }
                } else {
                    let displayValues: [Float]
                    if values.count >= 200 {
                        let start = values.count / 5
                        let count = max(2, values.count * 3 / 5)
                        displayValues = Array(values[start..<min(values.count, start + count)])
                    } else {
                        displayValues = values
                    }
                    for (index, rawValue) in displayValues.enumerated() {
                        let value = rawValue.isFinite ? rawValue : low
                        let normalized = min(1, max(0, (value - low) / span))
                        let y = size.height - CGFloat(normalized) * (size.height - 8) - 4
                        let point = CGPoint(x: CGFloat(index) / CGFloat(max(1, displayValues.count - 1)) * size.width, y: y)
                        if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }
                context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: isLive ? 1.9 : 2.0, lineCap: .round, lineJoin: .round))
            }
            .clipped()
        }
    }
}
