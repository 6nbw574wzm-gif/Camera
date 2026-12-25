import SwiftUI
import Metal

/// Full-bleed instrument composition. Camera/scan ownership remains in HeartBeatLens;
/// this view only composes the microscope optics, existing Metal shader and LCD.
struct HeartBeatLensInstrumentView: View {
    let cameraEngine: ZeroCopyCameraEngine
    let metalDevice: MTLDevice?
    let renderBridge: VascularRenderStateBridge
    let thermalProfile: ThermalRenderProfile
    let fingerPresent: Bool
    let bpm: Double?
    let signalQuality: Double
    let ppg: [Float]
    let ppgTimestamps: [TimeInterval]
    let ecg: [Float]
    let abp: [Float]
    let inferenceStatus: String
    var scanProgress: Double = 0.0
    var statusHint: String? = nil

    private let chassis = Color(red: 0.042, green: 0.046, blue: 0.052)

    var body: some View {
        GeometryReader { safeProxy in
            let safeTop = safeProxy.safeAreaInsets.top
            let safeBottom = safeProxy.safeAreaInsets.bottom
            let width = safeProxy.size.width
            let fullHeight = safeProxy.size.height + safeTop + safeBottom
            let layout = InstrumentLayout(
                width: width,
                height: fullHeight,
                safeTop: safeTop,
                safeBottom: safeBottom
            )

            ZStack(alignment: .top) {
                // Layer 1 (Bottom): Brushed dark-titanium LCD chassis (CardioLCDView untouched inside)
                lcdHousing(layout: layout)
                    .frame(width: layout.lcdHousingWidth, height: layout.lcdHousingHeight)
                    .offset(y: layout.lcdTopY)
                    .zIndex(1)

                // Layer 2 (Middle): Cylindrical brushed-metal collar tucked under lens curve
                lensCollarAssembly(
                    width: layout.collarWidth,
                    totalHeight: layout.collarTotalHeight,
                    topOverlap: layout.collarTopOverlap,
                    exposedHeight: layout.visibleNeckHeight
                )
                .offset(y: layout.collarTopY)
                .zIndex(2)

                // Layer 3 (Front): Precision machined anodized microscope optical barrel
                microscopeLens(outerSize: layout.lensSize)
                    .frame(width: layout.lensSize, height: layout.lensSize)
                    .offset(y: layout.topInset)
                    .zIndex(3)
            }
            .frame(width: width, height: fullHeight, alignment: .top)
            .offset(y: -safeTop)
        }
        .background {
            carbonFiberBackground
                .ignoresSafeArea()
        }
        .background(chassis.ignoresSafeArea())
    }

    // MARK: - Microscope Optical Barrel

    private func microscopeLens(outerSize: CGFloat) -> some View {
        let glassSize = outerSize * 0.815
        return ZStack {
            // Grounded ambient + directional drop shadow onto carbon fiber & collar
            Circle()
                .fill(Color.black)
                .shadow(color: .black.opacity(0.92), radius: outerSize * 0.046, y: outerSize * 0.028)
                .shadow(color: .black.opacity(0.65), radius: outerSize * 0.016, y: outerSize * 0.010)

            // Outer bright machined silver-titanium chamfer ring
            // AngularGradient: 0.0 = 3 o'clock (clockwise); 0.625 = 10:30 (key light), 0.10 = 4:15 (secondary glint)
            Circle()
                .fill(AngularGradient(
                    stops: [
                        .init(color: Color(white: 0.88), location: 0.00),
                        .init(color: Color(white: 0.94), location: 0.07),
                        .init(color: Color(white: 0.44), location: 0.18),
                        .init(color: Color(white: 0.24), location: 0.30),
                        .init(color: Color(white: 0.36), location: 0.44),
                        .init(color: Color(white: 0.68), location: 0.56),
                        .init(color: Color(white: 0.96), location: 0.67),
                        .init(color: Color(white: 0.92), location: 0.76),
                        .init(color: Color(white: 0.34), location: 0.88),
                        .init(color: Color(white: 0.88), location: 1.00)
                    ],
                    center: .center
                ))
                .overlay(
                    Circle().stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.85), .white.opacity(0.28), .black.opacity(0.55), .white.opacity(0.45)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: max(1.1, outerSize * 0.0042)
                    )
                )

            // Crisp dark machining groove separating outer silver chamfer from gunmetal barrel
            Circle()
                .fill(Color(white: 0.055))
                .padding(outerSize * 0.018)

            // Main anodized gunmetal barrel ring (lifted out of black into true metallic contrast)
            Circle()
                .fill(AngularGradient(
                    stops: [
                        .init(color: Color(white: 0.44), location: 0.00),
                        .init(color: Color(white: 0.50), location: 0.09),
                        .init(color: Color(white: 0.18), location: 0.24),
                        .init(color: Color(white: 0.14), location: 0.38),
                        .init(color: Color(white: 0.32), location: 0.54),
                        .init(color: Color(white: 0.56), location: 0.68),
                        .init(color: Color(white: 0.48), location: 0.78),
                        .init(color: Color(white: 0.20), location: 0.90),
                        .init(color: Color(white: 0.44), location: 1.00)
                    ],
                    center: .center
                ))
                .padding(outerSize * 0.024)
                .overlay(
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.36), .white.opacity(0.08), .white.opacity(0.22)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: max(0.85, outerSize * 0.0026)
                        )
                        .padding(outerSize * 0.024)
                )

            // Recessed dark channel before inner chamfer
            Circle()
                .fill(Color.black.opacity(0.90))
                .padding(outerSize * 0.049)

            // Inner precision bright silver bevel lip
            Circle()
                .fill(AngularGradient(
                    stops: [
                        .init(color: Color(white: 0.78), location: 0.00),
                        .init(color: Color(white: 0.88), location: 0.09),
                        .init(color: Color(white: 0.28), location: 0.25),
                        .init(color: Color(white: 0.20), location: 0.42),
                        .init(color: Color(white: 0.84), location: 0.66),
                        .init(color: Color(white: 0.74), location: 0.78),
                        .init(color: Color(white: 0.26), location: 0.90),
                        .init(color: Color(white: 0.78), location: 1.00)
                    ],
                    center: .center
                ))
                .padding(outerSize * 0.055)
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.55), lineWidth: max(0.8, outerSize * 0.0024))
                        .padding(outerSize * 0.055)
                )

            // Deep matte black optical well wall
            Circle()
                .fill(RadialGradient(
                    colors: [Color(white: 0.02), Color(white: 0.065), Color.black],
                    center: .center,
                    startRadius: outerSize * 0.35,
                    endRadius: outerSize * 0.44
                ))
                .padding(outerSize * 0.072)
                .overlay(
                    Circle()
                        .stroke(Color.black.opacity(0.95), lineWidth: 1.5)
                        .padding(outerSize * 0.072)
                )

            // Optical viewport (Camera preview / Metal vascular renderer untouched)
            ZStack {
                FullScreenCameraEVMPreviewView(cameraEngine: cameraEngine, evmOverlayOpacity: 0)
                    .frame(width: glassSize, height: glassSize)
                    .clipShape(Circle())
                    .opacity(fingerPresent ? 0 : 1)

                ProceduralVascularMetalView(
                    device: metalDevice,
                    renderBridge: renderBridge,
                    thermalProfile: thermalProfile,
                    isPaused: !fingerPresent
                )
                .frame(width: glassSize, height: glassSize)
                .clipShape(Circle())
                .opacity(fingerPresent ? 1 : 0)

                // Optical peripheral lens depth vignette
                Circle()
                    .fill(RadialGradient(
                        colors: [.clear, .clear, .black.opacity(0.38)],
                        center: .center,
                        startRadius: glassSize * 0.31,
                        endRadius: glassSize * 0.52
                    ))
                    .allowsHitTesting(false)

                // Subtle glass edge reflection without hazing the vascular center
                Circle()
                    .fill(LinearGradient(
                        colors: [.white.opacity(0.11), .clear, .clear, .white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .allowsHitTesting(false)

                // Refined precision inner eyepiece tick reticule (compact & peripheral)
                LensTickMarks(isMajor: false)
                    .stroke(Color.white.opacity(0.42), style: StrokeStyle(lineWidth: 0.65, lineCap: .round))
                    .padding(glassSize * 0.010)
                    .allowsHitTesting(false)

                LensTickMarks(isMajor: true)
                    .stroke(Color.white.opacity(0.72), style: StrokeStyle(lineWidth: 0.95, lineCap: .round))
                    .padding(glassSize * 0.010)
                    .allowsHitTesting(false)
            }
            .frame(width: glassSize, height: glassSize)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.black.opacity(0.96), lineWidth: 2.0))
            .shadow(color: .black.opacity(0.82), radius: 6, y: 2)
        }
        .frame(width: outerSize, height: outerSize)
    }

    // MARK: - Cylindrical Brushed-Metal Lens Collar

    private func lensCollarAssembly(
        width: CGFloat,
        totalHeight: CGFloat,
        topOverlap: CGFloat,
        exposedHeight: CGFloat
    ) -> some View {
        let fastenerDiameter = min(13.0, max(9.5, exposedHeight * 0.44))
        let fastenerCenterY = topOverlap + exposedHeight * 0.50

        return ZStack(alignment: .top) {
            // Cylindrical anodized titanium/aluminum shaft with strong symmetric left/right specular bands
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(white: 0.055), location: 0.00),
                        .init(color: Color(white: 0.24),  location: 0.07),
                        .init(color: Color(white: 0.46),  location: 0.16),
                        .init(color: Color(white: 0.26),  location: 0.27),
                        .init(color: Color(white: 0.11),  location: 0.48),
                        .init(color: Color(white: 0.16),  location: 0.68),
                        .init(color: Color(white: 0.40),  location: 0.85),
                        .init(color: Color(white: 0.20),  location: 0.94),
                        .init(color: Color(white: 0.05),  location: 1.00)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                ))
                .frame(width: width, height: totalHeight)
                .overlay(
                    // Tight cast shadow hugging only the upper overhang under the round barrel
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.86), location: 0.00),
                            .init(color: .black.opacity(0.62), location: 0.42),
                            .init(color: .black.opacity(0.18), location: 0.64),
                            .init(color: .clear, location: 0.82),
                            .init(color: .black.opacity(0.28), location: 1.00)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.22), .white.opacity(0.08), .white.opacity(0.20)],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: 0.7
                        )
                )
                .shadow(color: .black.opacity(0.75), radius: 6, y: 2)

            // Bright machined base flange seam resting flush on the LCD housing top edge
            Rectangle()
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(white: 0.10), location: 0.00),
                        .init(color: Color(white: 0.50), location: 0.18),
                        .init(color: Color(white: 0.20), location: 0.50),
                        .init(color: Color(white: 0.44), location: 0.84),
                        .init(color: Color(white: 0.08), location: 1.00)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                ))
                .frame(width: width * 1.04, height: 3.2)
                .overlay(alignment: .top) {
                    Rectangle().fill(Color.white.opacity(0.28)).frame(height: 0.6)
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color.black.opacity(0.95)).frame(height: 1.0)
                }
                .offset(y: totalHeight - 3.2)

            // Single centered recessed socket fastener with crisp machined bevel
            centerRecessedFastener(diameter: fastenerDiameter)
                .offset(y: fastenerCenterY - fastenerDiameter * 0.5)
        }
        .frame(width: width * 1.04, height: totalHeight, alignment: .top)
        .accessibilityHidden(true)
    }

    private func centerRecessedFastener(diameter: CGFloat) -> some View {
        ZStack {
            // Recessed counterbore shadow with machined outer chamfer
            Circle()
                .fill(Color.black.opacity(0.92))
                .frame(width: diameter * 1.26, height: diameter * 1.26)
                .overlay(
                    Circle().stroke(
                        LinearGradient(
                            colors: [.black.opacity(0.7), .white.opacity(0.36)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                )

            // Machined steel screw head
            Circle()
                .fill(LinearGradient(
                    colors: [Color(white: 0.72), Color(white: 0.22), Color(white: 0.48)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: diameter, height: diameter)
                .overlay(Circle().stroke(Color.black.opacity(0.92), lineWidth: 0.7))

            // Hex / socket recess core
            Circle()
                .fill(Color(white: 0.06))
                .frame(width: diameter * 0.44, height: diameter * 0.44)
                .overlay(
                    Circle().stroke(Color.white.opacity(0.35), lineWidth: 0.55)
                )
        }
    }

    // MARK: - Brushed Dark-Titanium LCD Chassis (CardioLCDView Inside Untouched)

    private func lcdHousing(layout: InstrumentLayout) -> some View {
        let radius = layout.chassisCornerRadius
        return ZStack(alignment: .top) {
            // Outer machined dark-titanium aluminum body (lifted from dead black to distinct brushed metal)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(white: 0.245), location: 0.00),
                        .init(color: Color(white: 0.185), location: 0.08),
                        .init(color: Color(white: 0.135), location: 0.42),
                        .init(color: Color(white: 0.095), location: 1.00)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                // Top metal forehead directional sheen + subtle horizontal brushed reflection
                .overlay(alignment: .top) {
                    ZStack {
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.18), location: 0.00),
                                .init(color: .white.opacity(0.08), location: 0.42),
                                .init(color: .clear, location: 1.00)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.12), location: 0.00),
                                .init(color: .white.opacity(0.03), location: 0.38),
                                .init(color: .black.opacity(0.10), location: 0.75),
                                .init(color: .white.opacity(0.06), location: 1.00)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
                    .frame(height: layout.foreheadHeight + 2)
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
                // Tight contact shadow directly beneath the cylindrical lens collar
                .overlay(alignment: .top) {
                    Ellipse()
                        .fill(Color.black.opacity(0.68))
                        .frame(width: layout.collarWidth * 1.06, height: 7)
                        .blur(radius: 2.5)
                        .offset(y: -2)
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
                // Secondary inner top-bevel shoulder highlight (gives perceived wall thickness)
                .overlay(
                    RoundedRectangle(cornerRadius: max(8, radius - 1.5), style: .continuous)
                        .stroke(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(0.24), location: 0.00),
                                    .init(color: Color.white.opacity(0.05), location: 0.16),
                                    .init(color: Color.black.opacity(0.45), location: 1.00)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.0
                        )
                        .padding(1.5)
                )
                // Crisp machined outer chamfer highlight separating chassis from carbon fiber
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .stroke(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(0.76), location: 0.00),
                                    .init(color: Color.white.opacity(0.38), location: 0.07),
                                    .init(color: Color.white.opacity(0.18), location: 0.45),
                                    .init(color: Color.white.opacity(0.11), location: 1.00)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.25
                        )
                )
                .shadow(color: .black.opacity(0.90), radius: 16, y: 8)

            // Recessed CNC screen aperture holding the untouched CardioLCDView
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black)
                .overlay(
                    CardioLCDView(
                        fingerPresent: fingerPresent,
                        bpm: bpm,
                        signalQuality: signalQuality,
                        ppg: ppg,
                        ppgTimestamps: ppgTimestamps,
                        ecg: ecg,
                        abp: abp,
                        inferenceStatus: inferenceStatus,
                        progress: scanProgress,
                        statusHint: statusHint
                    )
                    .padding(1.5)
                )
                // Subtle recessed depth shadow along top edge of glass cutout
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [.black.opacity(0.36), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 5)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .allowsHitTesting(false)
                }
                // Inner cutout chamfer: dark upper lip + fine lower-edge metallic catch-light
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.black.opacity(0.95), location: 0.00),
                                    .init(color: Color.black.opacity(0.65), location: 0.25),
                                    .init(color: Color.white.opacity(0.16), location: 0.72),
                                    .init(color: Color.white.opacity(0.30), location: 1.00)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1.15
                        )
                        .allowsHitTesting(false)
                )
                .padding(.top, layout.foreheadHeight)
                .padding(.leading, layout.sideBezel)
                .padding(.trailing, layout.sideBezel)
                .padding(.bottom, layout.bottomBezel)
        }
    }

    // MARK: - Studio-Lit Matte Carbon Fiber Backplate

    private var carbonFiberBackground: some View {
        ZStack {
            // Directional graphite-charcoal base lit from top-left
            LinearGradient(
                stops: [
                    .init(color: Color(red: 0.145, green: 0.152, blue: 0.162), location: 0.00),
                    .init(color: Color(red: 0.088, green: 0.094, blue: 0.102), location: 0.34),
                    .init(color: Color(red: 0.052, green: 0.056, blue: 0.062), location: 0.70),
                    .init(color: Color(red: 0.036, green: 0.040, blue: 0.045), location: 1.00)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                let pitch = max(4.8, size.width / 80.0)
                let rows = Int(size.height / pitch) + 2
                let cols = Int(size.width / pitch) + 2

                var brightPath = Path()
                var darkPath = Path()
                var sheenPath = Path()

                for row in 0..<rows {
                    for col in 0..<cols {
                        let x = CGFloat(col) * pitch
                        let y = CGFloat(row) * pitch
                        let phase = (row + col * 3) % 8
                        let bright = phase < 4
                        let horizontal = ((row + col) % 4) < 2

                        let rect: CGRect
                        if horizontal {
                            rect = CGRect(
                                x: x + 0.35,
                                y: y + pitch * 0.35,
                                width: pitch * 0.90,
                                height: pitch * 0.28
                            )
                        } else {
                            rect = CGRect(
                                x: x + pitch * 0.35,
                                y: y + 0.35,
                                width: pitch * 0.28,
                                height: pitch * 0.90
                            )
                        }

                        if bright {
                            brightPath.addRoundedRect(in: rect, cornerSize: CGSize(width: pitch * 0.09, height: pitch * 0.09))
                            if (row + col) % 2 == 0 {
                                sheenPath.move(to: CGPoint(x: rect.minX + 0.5, y: rect.minY + 0.5))
                                sheenPath.addLine(to: CGPoint(x: rect.maxX - 0.5, y: rect.minY + 0.5))
                            }
                        } else {
                            darkPath.addRoundedRect(in: rect, cornerSize: CGSize(width: pitch * 0.09, height: pitch * 0.09))
                        }
                    }
                }

                context.fill(darkPath, with: .color(.black.opacity(0.42)))
                context.fill(brightPath, with: .color(.white.opacity(0.105)))
                context.stroke(sheenPath, with: .color(.white.opacity(0.062)), lineWidth: 0.5)
            }

            // Soft top-left studio key light wash (illuminates weave around Dynamic Island & upper-left barrel)
            RadialGradient(
                colors: [
                    Color.white.opacity(0.15),
                    Color.white.opacity(0.06),
                    Color.clear
                ],
                center: UnitPoint(x: 0.18, y: 0.12),
                startRadius: 20,
                endRadius: 430
            )

            // Gentle bottom-right ambient falloff (keeps depth without crushing the frame to pure black)
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.00),
                    .init(color: .clear, location: 0.55),
                    .init(color: .black.opacity(0.28), location: 1.00)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

// MARK: - Multi-Device Adaptive Geometry

private struct InstrumentLayout {
    let topInset: CGFloat
    let bottomInset: CGFloat
    let lensSize: CGFloat
    let visibleNeckHeight: CGFloat
    let collarTopOverlap: CGFloat
    let collarWidth: CGFloat
    let collarTotalHeight: CGFloat
    let collarTopY: CGFloat
    let lcdTopY: CGFloat
    let lcdHousingWidth: CGFloat
    let lcdHousingHeight: CGFloat
    let foreheadHeight: CGFloat
    let sideBezel: CGFloat
    let bottomBezel: CGFloat
    let chassisCornerRadius: CGFloat

    init(width: CGFloat, height: CGFloat, safeTop: CGFloat, safeBottom: CGFloat) {
        let safeW = max(320.0, width)
        let safeH = max(540.0, height)

        // Position lens snugly below Dynamic Island / Notch / Status Bar on every iPhone
        let resolvedTopInset: CGFloat = safeTop > 0
            ? safeTop + max(4.0, min(8.0, safeH * 0.009))
            : 14.0
        let resolvedBottomInset: CGFloat = max(10.0, safeBottom * 0.50)
        let usableHeight = max(460.0, safeH - resolvedTopInset - resolvedBottomInset)

        // Continuous proportional split between microscope lens and LCD monitor
        // Guarantees >= 51.5% usable height for the LCD housing even on iPhone SE / Display Zoom
        var computedLens = min(safeW * 0.845, usableHeight * 0.420)
        let estimatedNeck = max(14.0, min(26.0, computedLens * 0.078))
        let minLCDHousing = max(292.0, usableHeight * 0.515)
        if usableHeight - computedLens - estimatedNeck < minLCDHousing {
            computedLens = max(188.0, usableHeight - estimatedNeck - minLCDHousing)
        }

        let computedNeck = max(14.0, min(28.0, computedLens * 0.078))
        let computedForehead = max(13.0, min(22.0, usableHeight * 0.025))
        let computedBottomBezel = max(8.5, min(13.0, usableHeight * 0.015))
        let computedSideBezel = max(6.0, min(9.0, safeW * 0.019))

        let horizontalMargin = max(8.0, min(14.0, safeW * 0.028))
        let overlap = computedLens * 0.095
        let lensBottomY = resolvedTopInset + computedLens
        let computedLCDHousingH = max(276.0, usableHeight - computedLens - computedNeck)

        self.topInset = resolvedTopInset
        self.bottomInset = resolvedBottomInset
        self.lensSize = computedLens
        self.visibleNeckHeight = computedNeck
        self.collarTopOverlap = overlap
        self.collarWidth = computedLens * 0.48
        self.collarTotalHeight = overlap + computedNeck
        self.collarTopY = lensBottomY - overlap
        self.lcdTopY = lensBottomY + computedNeck
        self.lcdHousingWidth = max(0, safeW - horizontalMargin * 2)
        self.lcdHousingHeight = computedLCDHousingH
        self.foreheadHeight = computedForehead
        self.sideBezel = computedSideBezel
        self.bottomBezel = computedBottomBezel
        self.chassisCornerRadius = max(12.0, min(16.0, safeW * 0.036))
    }
}

// MARK: - Precision Eyepiece Reticule Ticks

private struct LensTickMarks: Shape {
    let isMajor: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = min(rect.width, rect.height) * 0.494
        let tickLength = isMajor ? min(rect.width, rect.height) * 0.034 : min(rect.width, rect.height) * 0.017

        for index in 0..<120 {
            let major = index % 10 == 0
            guard major == isMajor else { continue }
            let angle = Double(index) / 120.0 * .pi * 2.0 - .pi / 2.0
            let cosA = CGFloat(cos(angle))
            let sinA = CGFloat(sin(angle))
            let innerRadius = outerRadius - tickLength

            path.move(to: CGPoint(x: center.x + cosA * innerRadius, y: center.y + sinA * innerRadius))
            path.addLine(to: CGPoint(x: center.x + cosA * outerRadius, y: center.y + sinA * outerRadius))
        }
        return path
    }
}
