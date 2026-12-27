import SwiftUI

// MARK: - Unified Theme-Blue Brand Palette & High-Contrast Multi-State Gradients

enum SuperRayBrandPalette {
    // Unified Brand Blue (`#066FF0` in Light Mode, `#52ADFF` in Dark Mode)
    static let themeBlueLight = Color(red: 6.0 / 255.0, green: 111.0 / 255.0, blue: 240.0 / 255.0) // #066FF0
    static let themeBlueDark = Color(red: 0.320, green: 0.680, blue: 1.000)                        // #52ADFF

    // Official Google Gemini Editorial Harmonics (Cobalt -> Cornflower -> Iris -> Orchid -> Blossom Rose)
    static let geminiSapphire = Color(red: 0.145, green: 0.405, blue: 0.975)  // #2567F9
    static let geminiCornflower = Color(red: 0.290, green: 0.545, blue: 0.995) // #4A8BFE
    static let geminiIndigo = Color(red: 0.445, green: 0.400, blue: 0.980)    // #7166FA
    static let geminiViolet = Color(red: 0.655, green: 0.405, blue: 0.955)    // #A767F4
    static let geminiCyan = Color(red: 0.345, green: 0.690, blue: 1.000)      // #58B0FF
    static let geminiRose = Color(red: 0.885, green: 0.425, blue: 0.665)      // #E26CAA

    // Standard Ray Gradient Stops (Idle)
    static let rayElectricBlueLight = Color(red: 6.0 / 255.0, green: 111.0 / 255.0, blue: 240.0 / 255.0) // #066FF0
    static let rayLuminousCyanLight = Color(red: 0.000, green: 0.840, blue: 0.910) // #00D6E8
    static let rayElectricBlueDark = Color(red: 0.120, green: 0.560, blue: 1.000)  // #1F8FFF
    static let rayLuminousCyanDark = Color(red: 0.020, green: 0.960, blue: 0.920)  // #05F5EB

    // Failure Crimson-Coral Warning Gradient
    static let failureCrimson = Color(red: 0.93, green: 0.08, blue: 0.25)          // #ED1440
    static let failureDeepRuby = Color(red: 0.80, green: 0.04, blue: 0.20)         // #CC0A33
    static let failureCoral = Color(red: 1.00, green: 0.36, blue: 0.24)            // #FF5C3D

    /// Gradient for the `Ray` emblem. When `insideGlassOrb && status == .connected`,
    /// flips to pure radiant white-ice so contrast is razor-sharp over the ignited sapphire-indigo orb!
    static func rayGradient(
        for status: SuperRayConnectionStatus,
        scheme: ColorScheme,
        insideGlassOrb: Bool = false
    ) -> LinearGradient {
        switch status {
        case .failed:
            if scheme == .light && insideGlassOrb {
                return LinearGradient(
                    colors: [failureDeepRuby, failureCrimson, failureCoral],
                    startPoint: UnitPoint(x: 0.08, y: 0.88),
                    endPoint: UnitPoint(x: 0.88, y: 0.12)
                )
            }
            return LinearGradient(
                colors: [failureCrimson, failureCoral],
                startPoint: UnitPoint(x: 0.10, y: 0.85),
                endPoint: UnitPoint(x: 0.88, y: 0.14)
            )

        case .connected:
            if insideGlassOrb {
                // Pure crystal glass block emblem: serene luminous crystal white-ice in Dark Mode;
                // pure high-contrast royal cobalt-sapphire in Light Mode (~6:1 contrast, zero clutter!)
                return LinearGradient(
                    colors: scheme == .dark
                        ? [
                            Color.white,
                            Color(red: 0.80, green: 0.94, blue: 1.00),
                        ]
                        : [
                            Color(red: 0.020, green: 0.275, blue: 0.920),
                            Color(red: 0.055, green: 0.495, blue: 1.000),
                        ],
                    startPoint: UnitPoint(x: 0.14, y: 0.86),
                    endPoint: UnitPoint(x: 0.86, y: 0.12)
                )
            }
            // Wordmark beam in Light Mode uses deeper saturated azure-cyan so it pops against bright aurora
            let colors: [Color] = scheme == .dark
                ? [rayElectricBlueDark, rayLuminousCyanDark, Color(red: 0.72, green: 1.0, blue: 0.98)]
                : [Color(red: 0.02, green: 0.34, blue: 0.95), Color(red: 0.00, green: 0.62, blue: 0.94)]
            return LinearGradient(
                colors: colors,
                startPoint: UnitPoint(x: 0.08, y: 0.86),
                endPoint: UnitPoint(x: 0.88, y: 0.12)
            )

        case .disconnected, .connecting, .disconnecting:
            let colors: [Color] = scheme == .dark
                ? [rayElectricBlueDark, rayLuminousCyanDark]
                : (insideGlassOrb
                    ? [Color(red: 0.02, green: 0.38, blue: 0.97), Color(red: 0.00, green: 0.76, blue: 0.89)]
                    : [themeBlueLight, rayLuminousCyanLight])
            return LinearGradient(
                colors: colors,
                startPoint: UnitPoint(x: 0.10, y: 0.84),
                endPoint: UnitPoint(x: 0.84, y: 0.16)
            )
        }
    }

    static func wordmarkLetterGradient(for status: SuperRayConnectionStatus, scheme: ColorScheme) -> LinearGradient {
        if status == .failed {
            let c1 = scheme == .dark ? Color(red: 1.0, green: 0.44, blue: 0.52) : failureDeepRuby
            let c2 = scheme == .dark ? Color(red: 1.0, green: 0.60, blue: 0.46) : failureCrimson
            return LinearGradient(colors: [c1, c2], startPoint: .leading, endPoint: .trailing)
        }
        if scheme == .dark {
            if status == .connected {
                return LinearGradient(
                    colors: [Color(red: 0.74, green: 0.90, blue: 1.0), Color.white],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
            return LinearGradient(
                colors: [themeBlueDark, Color(red: 0.24, green: 0.64, blue: 1.0)],
                startPoint: .leading,
                endPoint: .trailing
            )
        } else {
            // Unified pure `#066FF0` across Light Mode on all `Super` + `Ray` wordmark letters
            return LinearGradient(
                colors: [themeBlueLight, themeBlueLight],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }
}

// MARK: - Custom Bespoke Speed-Test Gauge Icon (Replaces Cluttered SF Symbol `speedometer`)

struct SpeedTestIconView: View {
    var size: CGFloat = 28
    var isTesting: Bool = false
    var isDisabled: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @State private var sweepAngle: Double = 36

    private var strokeGradient: AngularGradient {
        if isDisabled {
            return AngularGradient(
                colors: [Color.secondary.opacity(0.38), Color.secondary.opacity(0.38)],
                center: .center
            )
        }
        let startColor = colorScheme == .dark
            ? Color(red: 0.36, green: 0.72, blue: 1.0)
            : SuperRayBrandPalette.themeBlueLight
        let midColor = colorScheme == .dark
            ? Color(red: 0.04, green: 0.92, blue: 0.95)
            : Color(red: 0.00, green: 0.70, blue: 0.95)
        let endColor = colorScheme == .dark
            ? Color(red: 0.66, green: 0.46, blue: 1.0)
            : SuperRayBrandPalette.geminiIndigo

        return AngularGradient(
            gradient: Gradient(colors: [startColor, midColor, endColor, startColor]),
            center: .center,
            startAngle: .degrees(135),
            endAngle: .degrees(495)
        )
    }

    private var needleColor: Color {
        if isDisabled {
            return Color.secondary.opacity(0.45)
        }
        return colorScheme == .dark ? Color.white : SuperRayBrandPalette.themeBlueLight
    }

    var body: some View {
        let trackWidth = max(1.8, size * 0.115)
        let arcRadius = size * 0.39
        let cx = size * 0.50
        let cy = size * 0.55
        let sparkDeg: Double = isTesting ? 0.0 : -34.0
        let sparkRad = sparkDeg * .pi / 180.0
        let sparkDotSize = max(2.4, trackWidth * 1.05)
        let pivotDotSize = max(3.6, size * 0.185)

        ZStack {
            // Subtle background track arc (256° open bottom)
            SpeedGaugeArcShape(startDeg: 142, endDeg: 398)
                .stroke(
                    isDisabled
                        ? Color.secondary.opacity(0.22)
                        : (colorScheme == .dark ? Color.white.opacity(0.18) : SuperRayBrandPalette.themeBlueLight.opacity(0.16)),
                    style: StrokeStyle(lineWidth: trackWidth, lineCap: .round)
                )

            // Vibrant luminous active sweep arc
            SpeedGaugeArcShape(
                startDeg: 142,
                endDeg: isTesting ? 360 : 326
            )
            .stroke(
                strokeGradient,
                style: StrokeStyle(lineWidth: trackWidth, lineCap: .round)
            )

            // Fast-zone accent spark dot at exact active arc endpoint
            Circle()
                .fill(isDisabled ? Color.secondary.opacity(0.32) : SuperRayBrandPalette.geminiCyan)
                .frame(width: sparkDotSize, height: sparkDotSize)
                .position(
                    x: cx + CGFloat(cos(sparkRad)) * arcRadius,
                    y: cy + CGFloat(sin(sparkRad)) * arcRadius
                )
                .opacity(isTesting ? 0.98 : 0.90)

            // Crisp tapered indicator needle rotating around exact (0.50, 0.55) pivot
            SpeedGaugeNeedleShape()
                .fill(needleColor)
                .rotationEffect(
                    .degrees(isTesting ? sweepAngle : 44),
                    anchor: UnitPoint(x: 0.50, y: 0.55)
                )

            // Center pivot jewel dot
            Circle()
                .fill(needleColor)
                .frame(width: pivotDotSize, height: pivotDotSize)
                .position(x: cx, y: cy)
        }
        .frame(width: size, height: size)
        .onAppear {
            if isTesting {
                startNeedleSweep()
            }
        }
        .onChange(of: isTesting) { _, testing in
            if testing {
                startNeedleSweep()
            } else {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.68)) {
                    sweepAngle = 44
                }
            }
        }
    }

    private func startNeedleSweep() {
        var resetTx = Transaction()
        resetTx.disablesAnimations = true
        withTransaction(resetTx) {
            sweepAngle = -84
        }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.62).repeatForever(autoreverses: true)) {
                sweepAngle = 92
            }
        }
    }
}

private struct SpeedGaugeArcShape: Shape {
    var startDeg: Double
    var endDeg: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.width * 0.50, y: rect.height * 0.55)
        let radius = min(rect.width, rect.height) * 0.39
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(startDeg),
            endAngle: .degrees(endDeg),
            clockwise: false
        )
        return path
    }
}

private struct SpeedGaugeNeedleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let s = min(rect.width, rect.height)
        let cx = rect.width * 0.50
        let cy = rect.height * 0.55
        let halfBase = max(1.1, s * 0.068)
        let tipY = cy - s * 0.305
        let baseY = cy + s * 0.025

        // Rounded tapered pointer needle anchored at (cx, cy) pointing straight up before rotation
        p.move(to: CGPoint(x: cx, y: tipY))
        p.addQuadCurve(
            to: CGPoint(x: cx + halfBase, y: baseY),
            control: CGPoint(x: cx + halfBase * 0.78, y: (tipY + baseY) * 0.52)
        )
        p.addQuadCurve(
            to: CGPoint(x: cx - halfBase, y: baseY),
            control: CGPoint(x: cx, y: baseY + halfBase * 0.9)
        )
        p.addQuadCurve(
            to: CGPoint(x: cx, y: tipY),
            control: CGPoint(x: cx - halfBase * 0.78, y: (tipY + baseY) * 0.52)
        )
        p.closeSubpath()
        return p
    }
}

// MARK: - Top Horizontal `Super ✦ Ray` Brand Wordmark View (Unified Theme Blue + High Contrast)

struct SuperRayWordmarkView: View {
    var status: SuperRayConnectionStatus = .disconnected
    var height: CGFloat = 32

    @Environment(\.colorScheme) private var colorScheme

    private var width: CGFloat {
        height * SuperRayWordmarkLettersShape.aspectRatio
    }

    var body: some View {
        ZStack {
            SuperRayWordmarkLettersShape()
                .fill(
                    SuperRayBrandPalette.wordmarkLetterGradient(for: status, scheme: colorScheme),
                    style: FillStyle(eoFill: true)
                )

            SuperRayWordmarkBeamShape()
                .fill(SuperRayBrandPalette.rayGradient(for: status, scheme: colorScheme, insideGlassOrb: false))
                .shadow(
                    color: beamGlowColor,
                    radius: status == .connected || status == .failed ? 7 : 0,
                    x: 0,
                    y: 0
                )
        }
        // Subtle luminous lift halo so the wordmark always cuts crisply through active aurora glows
        .shadow(
            color: wordmarkSeparationShadow,
            radius: status == .connected || status == .failed ? 9 : 0,
            x: 0,
            y: 0
        )
        .frame(width: width, height: height)
        .accessibilityLabel("SuperRay")
    }

    private var beamGlowColor: Color {
        switch status {
        case .connected:
            return colorScheme == .dark
                ? SuperRayBrandPalette.geminiCyan.opacity(0.65)
                : SuperRayBrandPalette.themeBlueLight.opacity(0.28)
        case .failed:
            return SuperRayBrandPalette.failureCrimson.opacity(colorScheme == .dark ? 0.60 : 0.25)
        default:
            return .clear
        }
    }

    private var wordmarkSeparationShadow: Color {
        guard status == .connected || status == .failed else { return .clear }
        if colorScheme == .light {
            return Color.white.opacity(0.88)
        }
        return status == .failed
            ? SuperRayBrandPalette.failureCrimson.opacity(0.32)
            : SuperRayBrandPalette.geminiSapphire.opacity(0.40)
    }
}

// MARK: - Standalone `✦` Shooting-Ray Emblem View (High-Contrast in Both Light & Dark Glass)

struct SuperRayMarkView: View {
    var status: SuperRayConnectionStatus = .disconnected
    var width: CGFloat = 82
    var insideGlassOrb: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private var height: CGFloat {
        width / SuperRayMarkShape.aspectRatio
    }

    var body: some View {
        SuperRayMarkShape()
            .fill(
                SuperRayBrandPalette.rayGradient(
                    for: status,
                    scheme: colorScheme,
                    insideGlassOrb: insideGlassOrb
                )
            )
            .overlay {
                if !insideGlassOrb {
                    SuperRayMarkShape()
                        .stroke(
                            rimStrokeGradient,
                            lineWidth: max(0.7, width * 0.012)
                        )
                }
            }
            .frame(width: width, height: height)
            // Optical center offset from official Icon Composer spec (-14/1024 x, +10/1024 y)
            .offset(x: -width * 0.018, y: height * 0.014)
    }

    private var rimStrokeGradient: LinearGradient {
        if insideGlassOrb && status == .connected {
            return LinearGradient(
                colors: colorScheme == .dark
                    ? [
                        Color.white.opacity(0.75),
                        Color(red: 0.68, green: 0.96, blue: 1.0).opacity(0.32),
                    ]
                    : [
                        Color.white.opacity(0.78),
                        Color(red: 0.02, green: 0.32, blue: 0.92).opacity(0.28),
                    ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        if colorScheme == .light && insideGlassOrb {
            let edgeColor = status == .failed
                ? SuperRayBrandPalette.failureDeepRuby.opacity(0.38)
                : Color(red: 0.0, green: 0.30, blue: 0.90).opacity(0.22)
            return LinearGradient(
                colors: [Color.white.opacity(0.65), edgeColor],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [
                Color.white.opacity(colorScheme == .dark ? 0.45 : 0.35),
                Color.white.opacity(0.05),
                .clear,
            ],
            startPoint: .top,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Subtle Poised Rim Breathing Glow ("蓄势待发" — Understated, Quiet Rim Halo without Exaggerated Waves)

struct PoisedEnergyChargeHaloView: View {
    let isActive: Bool
    let climaxBoost: CGFloat
    let diameter: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var coronaRotation: Double = 0.0
    @State private var subtleBreathe: Bool = false

    private static let coronaColors: [Color] = [
        SuperRayBrandPalette.geminiSapphire,
        SuperRayBrandPalette.geminiCyan,
        SuperRayBrandPalette.geminiViolet,
        SuperRayBrandPalette.geminiSapphire,
    ]

    var body: some View {
        Circle()
            .strokeBorder(
                AngularGradient(
                    gradient: Gradient(colors: Self.coronaColors),
                    center: .center
                ),
                lineWidth: diameter * (0.045 + climaxBoost * 0.015)
            )
            .frame(
                width: diameter * (1.05 - climaxBoost * 0.03),
                height: diameter * (1.05 - climaxBoost * 0.03)
            )
            .rotationEffect(.degrees(coronaRotation))
            .blur(radius: diameter * 0.045)
            .scaleEffect(subtleBreathe ? 0.985 : 1.015)
            .opacity(isActive ? (colorScheme == .dark ? 0.48 : 0.34) : 0.0)
            .animation(.easeInOut(duration: 0.24), value: isActive)
            .allowsHitTesting(false)
            .onAppear {
                if isActive { startChargeLoops() }
            }
            .onChange(of: isActive) { _, active in
                if active { startChargeLoops() }
            }
    }

    private func startChargeLoops() {
        guard !reduceMotion else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            coronaRotation = 0.0
            subtleBreathe = false
        }
        DispatchQueue.main.async {
            withAnimation(.linear(duration: 3.0).repeatForever(autoreverses: false)) {
                coronaRotation = 360.0
            }
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                subtleBreathe = true
            }
        }
    }
}

// MARK: - Delicate "小惊喜" In-Place Jewel Sparkle & Whisper Micro-Ripple Easter Egg
// Restrained, compact, and charming right around the crystal orb (`diameter * 2.45`) — never exaggerated!

struct SaluteCannonBurstView: View, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private enum JewelTier {
        case heroStarWithComet // 10 hero 3-layer glowing `✦` stars with curved silk comet tails
        case microStar         // 18 delicate staggered twinkling `✦` micro-stars
        case bokehPearl        // 26 soft out-of-focus luminous nebula stardust pearls
    }

    private struct JewelMote {
        let baseAngle: CGFloat
        let spiralCurl: CGFloat
        let radialReach: CGFloat
        let size: CGFloat
        let colorIndex: Int
        let tier: JewelTier
        let birthDelay: CGFloat
        let spinSpeed: CGFloat
        let twinkleFreq: CGFloat
        let phaseOffset: CGFloat
    }

    private static let motes: [JewelMote] = {
        var list: [JewelMote] = []

        // Tier 1: 10 Hero Jewel `✦` Stars with gracefully curving galaxy-arm comet trails
        for i in 0..<10 {
            let h1 = CGFloat((i * 61 + 17) % 97) / 97.0
            let h2 = CGFloat((i * 43 + 29) % 89) / 89.0
            let deg = (Double(i) / 10.0) * 360.0 + Double(h1 - 0.5) * 16.0
            let curlDir: CGFloat = (i % 2 == 0) ? 1.0 : -1.0
            list.append(
                JewelMote(
                    baseAngle: CGFloat(deg * .pi / 180.0),
                    spiralCurl: curlDir * (0.24 + h2 * 0.16),
                    radialReach: 0.68 + h1 * 0.28,
                    size: 10.5 + h2 * 4.5,
                    colorIndex: i,
                    tier: .heroStarWithComet,
                    birthDelay: CGFloat(i % 3) * 0.025,
                    spinSpeed: curlDir * (1.2 + h1 * 1.4),
                    twinkleFreq: 6.5 + h2 * 4.0,
                    phaseOffset: h1 * .pi * 2.0
                )
            )
        }

        // Tier 2: 18 Staggered Delicate Micro-Stars (`✦`) at inner & outer crowns
        for i in 0..<18 {
            let h1 = CGFloat((i * 73 + 31) % 101) / 101.0
            let h2 = CGFloat((i * 53 + 11) % 83) / 83.0
            let deg = (Double(i) / 18.0) * 360.0 + 10.0 + Double(h2 - 0.5) * 14.0
            let isSecondWave = (i % 2 == 1)
            list.append(
                JewelMote(
                    baseAngle: CGFloat(deg * .pi / 180.0),
                    spiralCurl: (isSecondWave ? -1.0 : 1.0) * (0.18 + h1 * 0.18),
                    radialReach: isSecondWave ? (0.42 + h2 * 0.26) : (0.58 + h1 * 0.36),
                    size: 5.5 + h2 * 3.8,
                    colorIndex: i + 2,
                    tier: .microStar,
                    birthDelay: isSecondWave ? (0.07 + h1 * 0.06) : (h2 * 0.03),
                    spinSpeed: (i % 2 == 0 ? 1.0 : -1.0) * (1.8 + h2 * 1.8),
                    twinkleFreq: 9.0 + h1 * 6.0,
                    phaseOffset: h2 * .pi * 2.0
                )
            )
        }

        // Tier 3: 26 Soft Out-of-Focus Bokeh Stardust Pearls (buoyant nebula mist)
        for i in 0..<26 {
            let h1 = CGFloat((i * 89 + 19) % 103) / 103.0
            let h2 = CGFloat((i * 37 + 47) % 97) / 97.0
            let deg = (Double(i) / 26.0) * 360.0 + Double(h1 - 0.5) * 18.0
            list.append(
                JewelMote(
                    baseAngle: CGFloat(deg * .pi / 180.0),
                    spiralCurl: (i % 2 == 0 ? 0.28 : -0.28) * (0.6 + h2 * 0.7),
                    radialReach: 0.36 + h1 * 0.62,
                    size: 3.2 + h2 * 4.6,
                    colorIndex: i + 1,
                    tier: .bokehPearl,
                    birthDelay: h1 * 0.09,
                    spinSpeed: 0,
                    twinkleFreq: 7.0 + h2 * 5.0,
                    phaseOffset: h1 * .pi * 2.0
                )
            )
        }

        return list
    }()

    private static let lightJewelPalette: [Color] = [
        SuperRayBrandPalette.geminiSapphire,
        SuperRayBrandPalette.geminiCornflower,
        SuperRayBrandPalette.geminiIndigo,
        SuperRayBrandPalette.geminiViolet,
        SuperRayBrandPalette.geminiRose,
    ]

    private static let darkJewelPalette: [Color] = [
        Color(red: 0.86, green: 0.94, blue: 1.00),
        SuperRayBrandPalette.geminiCornflower,
        SuperRayBrandPalette.geminiIndigo,
        SuperRayBrandPalette.geminiViolet,
        SuperRayBrandPalette.geminiRose,
    ]

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            guard progress > 0.002 && progress < 0.998 else { return }

            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            // Compact `2.45x` halo around the button (`0.5 / 2.45 = 0.204`) — intimate "小惊喜" scale!
            let orbR = min(size.width, size.height) * 0.204
            let maxSpan = min(size.width, size.height) * 0.455
            let palette = colorScheme == .dark ? Self.darkJewelPalette : Self.lightJewelPalette

            // Act I: Subtle Whisper Dewdrop Ripple right around the button rim (understated & gentle, never loud!)
            if progress < 0.72 {
                let wT = progress / 0.72
                let waveEase = 1.0 - pow(1.0 - wT, 2.5)
                let waveFade = Double(pow(max(0.0, 1.0 - wT), 1.85))
                let crestR = orbR * 0.98 + (maxSpan * 0.90 - orbR * 0.98) * waveEase
                let bandW = orbR * (0.20 + waveEase * 0.22)
                let innerR = max(0, crestR - bandW * 0.75)
                let outerR = crestR + bandW * 0.25
                let alpha = waveFade * (colorScheme == .dark ? 0.22 : 0.16)

                let rect = CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: SuperRayBrandPalette.geminiCyan.opacity(alpha * 0.45), location: 0.68),
                            .init(color: Color.white.opacity(alpha * 0.95), location: 0.88),
                            .init(color: .clear, location: 1.0),
                        ]),
                        center: center,
                        startRadius: innerR,
                        endRadius: outerR
                    )
                )
            }

            // Act II-A: Soft Internal Crystal Flash (Gentle inner gleam inside the glass button)
            if progress < 0.36 {
                let flashT = progress / 0.36
                let flashAlpha = Double(pow(1.0 - flashT, 2.3)) * (colorScheme == .dark ? 0.34 : 0.22)
                let flashR = orbR * (0.95 + flashT * 0.65)
                let flashRect = CGRect(x: center.x - flashR, y: center.y - flashR, width: flashR * 2, height: flashR * 2)
                context.fill(
                    Path(ellipseIn: flashRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            Color.white.opacity(flashAlpha),
                            SuperRayBrandPalette.geminiCyan.opacity(flashAlpha * 0.55),
                            .clear,
                        ]),
                        center: center,
                        startRadius: 0,
                        endRadius: flashR
                    )
                )
            }

            // Act II-B: Delicate Tapered Calligraphy Silk Whispers (Fine 1.8pt strokes tapered to 0pt tips)
            if progress < 0.58 {
                let ribT = progress / 0.58
                let ribEase = 1.0 - pow(1.0 - ribT, 3.5)
                let ribAlpha = Double(pow(1.0 - ribT, 1.75)) * (colorScheme == .dark ? 0.48 : 0.34)

                for arcIdx in 0..<3 {
                    let radiusScale: CGFloat = 1.0 - CGFloat(arcIdx) * 0.06
                    let arcR = orbR * 0.96 + (maxSpan * 0.78 * radiusScale - orbR * 0.96) * ribEase
                    let baseDeg = Double(arcIdx) * 120.0 + Double(ribEase) * 36.0
                    let spanDeg = 74.0 - Double(ribT) * 22.0
                    let col = palette[(arcIdx * 2) % palette.count]

                    let segCount = 7
                    for seg in 0..<segCount {
                        let f0 = Double(seg) / Double(segCount)
                        let f1 = Double(seg + 1) / Double(segCount)
                        let taper = sin(((f0 + f1) * 0.5) * .pi)
                        var segPath = Path()
                        segPath.addArc(
                            center: center,
                            radius: arcR,
                            startAngle: .degrees(baseDeg + f0 * spanDeg),
                            endAngle: .degrees(baseDeg + f1 * spanDeg),
                            clockwise: false
                        )
                        context.stroke(
                            segPath,
                            with: .color(col.opacity(ribAlpha * taper)),
                            style: StrokeStyle(
                                lineWidth: max(0.3, CGFloat(taper) * (1.8 * (1.0 - ribT * 0.65))),
                                lineCap: .round
                            )
                        )
                    }
                }
            }

            // Act III: Miniature "小惊喜" Jewel `✦` Sparkles, Gossamer Comet Tails & Floating Stardust Pearls
            for mote in Self.motes {
                guard progress > mote.birthDelay else { continue }
                let localT = min(1.0, (progress - mote.birthDelay) / max(0.1, 1.0 - mote.birthDelay))

                let outEase = 1.0 - pow(1.0 - localT, 3.8)
                let targetR = maxSpan * mote.radialReach
                let rNow = orbR * 0.84 + (targetR - orbR * 0.84) * outEase
                let thetaNow = mote.baseAngle + mote.spiralCurl * pow(localT, 1.25)
                let upwardFloat = -pow(localT, 1.6) * 11.0

                let pos = CGPoint(
                    x: center.x + cos(thetaNow) * rNow,
                    y: center.y + sin(thetaNow) * rNow + upwardFloat
                )

                let envelope: Double
                if localT < 0.12 {
                    envelope = Double(localT / 0.12)
                } else if localT < 0.42 {
                    envelope = 1.0
                } else {
                    envelope = Double(pow(max(0, 1.0 - (localT - 0.42) / 0.58), 1.75))
                }
                guard envelope > 0.015 else { continue }

                let col = palette[mote.colorIndex % palette.count]
                let twinkle = 0.62 + 0.38 * cos(localT * mote.twinkleFreq + mote.phaseOffset)
                let alpha = envelope * Double(0.75 + 0.25 * twinkle)

                switch mote.tier {
                case .heroStarWithComet:
                    // 1. Curved Tapered Silk Comet Trail behind the hero jewel star (4 trail steps)
                    if localT < 0.78 {
                        let trailSteps = 4
                        for s in 0..<trailSteps {
                            let back0 = max(0, localT - CGFloat(s) * 0.032)
                            let back1 = max(0, localT - CGFloat(s + 1) * 0.032)
                            guard back0 > back1 + 0.002 else { continue }

                            let e0 = 1.0 - pow(1.0 - back0, 3.8)
                            let e1 = 1.0 - pow(1.0 - back1, 3.8)
                            let r0 = orbR * 0.84 + (targetR - orbR * 0.84) * e0
                            let r1 = orbR * 0.84 + (targetR - orbR * 0.84) * e1
                            let a0 = mote.baseAngle + mote.spiralCurl * pow(back0, 1.25)
                            let a1 = mote.baseAngle + mote.spiralCurl * pow(back1, 1.25)
                            let u0 = -pow(back0, 1.6) * 11.0
                            let u1 = -pow(back1, 1.6) * 11.0

                            let p0 = CGPoint(x: center.x + cos(a0) * r0, y: center.y + sin(a0) * r0 + u0)
                            let p1 = CGPoint(x: center.x + cos(a1) * r1, y: center.y + sin(a1) * r1 + u1)
                            let decay = Double(trailSteps - s) / Double(trailSteps)

                            var seg = Path()
                            seg.move(to: p0)
                            seg.addLine(to: p1)
                            context.stroke(
                                seg,
                                with: .color(col.opacity(alpha * decay * 0.46)),
                                style: StrokeStyle(lineWidth: CGFloat(decay) * 1.8, lineCap: .round)
                            )
                        }
                    }

                    // 2. Three-Layer Glowing Jewel `✦` Star (Soft Radial Halo + Prism Concave Star + White Diamond Core!)
                    drawJewelFourPointStar(
                        in: &context,
                        at: pos,
                        armRadius: mote.size * 0.56 * (1.0 - localT * 0.30) * (0.80 + 0.20 * twinkle),
                        rotation: localT * mote.spinSpeed,
                        color: col,
                        alpha: alpha,
                        includeJewelHalo: true
                    )

                case .microStar:
                    drawJewelFourPointStar(
                        in: &context,
                        at: pos,
                        armRadius: mote.size * 0.52 * (1.0 - localT * 0.25) * (0.72 + 0.28 * twinkle),
                        rotation: localT * mote.spinSpeed,
                        color: col,
                        alpha: alpha * 0.92,
                        includeJewelHalo: false
                    )

                case .bokehPearl:
                    let bokehR = mote.size * (0.85 + 0.25 * twinkle) * (1.0 - localT * 0.20)
                    let rect = CGRect(x: pos.x - bokehR, y: pos.y - bokehR, width: bokehR * 2, height: bokehR * 2)
                    context.fill(
                        Path(ellipseIn: rect),
                        with: .radialGradient(
                            Gradient(colors: [
                                Color.white.opacity(alpha * (colorScheme == .dark ? 0.62 : 0.40)),
                                col.opacity(alpha * (colorScheme == .dark ? 0.48 : 0.36)),
                                .clear,
                            ]),
                            center: pos,
                            startRadius: 0,
                            endRadius: bokehR
                        )
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func drawJewelFourPointStar(
        in context: inout GraphicsContext,
        at pos: CGPoint,
        armRadius arm: CGFloat,
        rotation: CGFloat,
        color: Color,
        alpha: Double,
        includeJewelHalo: Bool
    ) {
        guard arm > 0.4 else { return }

        if includeJewelHalo {
            let haloR = arm * 2.4
            let haloRect = CGRect(x: pos.x - haloR, y: pos.y - haloR, width: haloR * 2, height: haloR * 2)
            context.fill(
                Path(ellipseIn: haloRect),
                with: .radialGradient(
                    Gradient(colors: [
                        color.opacity(alpha * (colorScheme == .dark ? 0.42 : 0.28)),
                        color.opacity(alpha * 0.10),
                        .clear,
                    ]),
                    center: pos,
                    startRadius: 0,
                    endRadius: haloR
                )
            )
        }

        let waist = arm * 0.20
        context.drawLayer { layer in
            layer.translateBy(x: pos.x, y: pos.y)
            layer.rotate(by: .radians(Double(rotation)))

            var star = Path()
            star.move(to: CGPoint(x: 0, y: -arm))
            star.addQuadCurve(to: CGPoint(x: arm, y: 0), control: CGPoint(x: waist, y: -waist))
            star.addQuadCurve(to: CGPoint(x: 0, y: arm), control: CGPoint(x: waist, y: waist))
            star.addQuadCurve(to: CGPoint(x: -arm, y: 0), control: CGPoint(x: -waist, y: waist))
            star.addQuadCurve(to: CGPoint(x: 0, y: -arm), control: CGPoint(x: -waist, y: -waist))
            star.closeSubpath()

            layer.fill(star, with: .color(color.opacity(alpha)))

            // Crisp pinpoint diamond-white core so every jewel star gleams with macro-lens precision
            if includeJewelHalo {
                let coreR = max(0.8, arm * 0.26)
                let coreRect = CGRect(x: -coreR, y: -coreR, width: coreR * 2, height: coreR * 2)
                layer.fill(Path(ellipseIn: coreRect), with: .color(Color.white.opacity(min(1.0, alpha * 1.1))))
            }
        }
    }
}

// MARK: - Soft Diffused Crimson Warning Bloom (Zero Hard Geometric O-Rings)

struct FailureCrimsonBurstView: View, Animatable {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            guard progress > 0.002 && progress < 0.998 else { return }

            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let baseR = min(size.width, size.height) * 0.20
            let maxR = min(size.width, size.height) * 0.45

            let eased = 1.0 - pow(1.0 - progress, 2.8)
            let fade = Double(pow(1.0 - progress, 1.5))

            let bloomR = baseR + (maxR * 0.90 - baseR) * eased
            let bloomRect = CGRect(x: center.x - bloomR, y: center.y - bloomR, width: bloomR * 2, height: bloomR * 2)
            context.fill(
                Path(ellipseIn: bloomRect),
                with: .radialGradient(
                    Gradient(colors: [
                        SuperRayBrandPalette.failureCrimson.opacity(fade * 0.46),
                        SuperRayBrandPalette.failureCoral.opacity(fade * 0.20),
                        .clear,
                    ]),
                    center: center,
                    startRadius: baseR * 0.2,
                    endRadius: bloomR
                )
            )

            // Tapered calligraphy crimson arcs instead of closed geometric circles
            for arcIdx in 0..<3 {
                let arcR = baseR * 0.95 + (maxR * 0.84 - baseR * 0.95) * eased
                let baseDeg = Double(arcIdx) * 120.0 + Double(eased) * 28.0
                let segCount = 6
                for seg in 0..<segCount {
                    let f0 = Double(seg) / Double(segCount)
                    let f1 = Double(seg + 1) / Double(segCount)
                    let taper = sin(((f0 + f1) * 0.5) * .pi)
                    var segPath = Path()
                    segPath.addArc(
                        center: center,
                        radius: arcR,
                        startAngle: .degrees(baseDeg + f0 * 78.0),
                        endAngle: .degrees(baseDeg + f1 * 78.0),
                        clockwise: false
                    )
                    context.stroke(
                        segPath,
                        with: .color(SuperRayBrandPalette.failureCrimson.opacity(fade * taper * 0.65)),
                        style: StrokeStyle(lineWidth: max(0.4, CGFloat(taper) * 2.2), lineCap: .round)
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Google Gemini iOS Neural Fluid Silk & Imagen Synthesis Metal GPU Background
// (Hardware-Accelerated Runtime MetalKit Fragment Shader — Zero TimelineView, Zero MeshGradient, 0% Idle GPU!)

struct CosmicBreathingBackground: View {
    let status: SuperRayConnectionStatus
    var isSynthesizing: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeminiMetalFluidView(
            status: status,
            isSynthesizing: isSynthesizing,
            isDark: colorScheme == .dark,
            reduceMotion: reduceMotion
        )
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Gemini iOS AI Status Typography Materialization & Thinking Shimmer

struct GeminiStatusTitleView: View {
    let status: SuperRayConnectionStatus
    var font: Font = AppTheme.heroTitleFont

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shimmerSweep: CGFloat = -0.6

    private var isThinking: Bool {
        status == .connecting || status == .disconnecting
    }

    var body: some View {
        ZStack {
            Text(status.localizedTitle)
                .id(status)
                .font(font)
                .foregroundStyle(status == .failed ? SuperRayBrandPalette.failureCrimson : Color.primary)
                .transition(.blurReplace)

            if isThinking && !reduceMotion {
                Text(status.localizedTitle)
                    .font(font)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                .clear,
                                SuperRayBrandPalette.geminiCyan,
                                colorScheme == .dark ? Color.white : SuperRayBrandPalette.geminiSapphire,
                                SuperRayBrandPalette.geminiViolet,
                                .clear,
                            ],
                            startPoint: UnitPoint(x: shimmerSweep - 0.35, y: 0.2),
                            endPoint: UnitPoint(x: shimmerSweep + 0.35, y: 0.8)
                        )
                    )
                    .allowsHitTesting(false)
            }
        }
        .animation(.smooth(duration: 0.36), value: status)
        .onAppear {
            if isThinking { startTextShimmer() }
        }
        .onChange(of: isThinking) { _, active in
            if active { startTextShimmer() }
        }
    }

    private func startTextShimmer() {
        guard !reduceMotion else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { shimmerSweep = -0.45 }
        DispatchQueue.main.async {
            withAnimation(.linear(duration: 1.45).repeatForever(autoreverses: false)) {
                shimmerSweep = 1.45
            }
        }
    }
}

// MARK: - Gemini Imagen Travelling Iridescent Rim Shimmer for Active Prompts / Docks

struct GeminiTravellingRimShimmer: View {
    var isActive: Bool
    var cornerRadius: CGFloat = 27
    var isCapsule: Bool = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0

    private static let rimSpectrum: [Color] = [
        .clear,
        .clear,
        SuperRayBrandPalette.geminiSapphire,
        SuperRayBrandPalette.geminiCyan,
        SuperRayBrandPalette.geminiViolet,
        SuperRayBrandPalette.geminiRose,
        .clear,
    ]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let span = hypot(w, h) * 1.18

            if w > 1 && h > 1 {
                Color.clear
                    .frame(width: w, height: h)
                    .overlay {
                        AngularGradient(
                            gradient: Gradient(colors: Self.rimSpectrum),
                            center: .center
                        )
                        .frame(width: span, height: span)
                        .rotationEffect(.degrees(angle))
                    }
                    .clipped()
                    .mask {
                        if isCapsule {
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white, lineWidth: 1.25)
                        } else {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(Color.white, lineWidth: 1.25)
                        }
                    }
            }
        }
        .opacity(isActive ? (colorScheme == .dark ? 0.85 : 0.72) : 0.0)
        .animation(.easeInOut(duration: 0.35), value: isActive)
        .allowsHitTesting(false)
        .onAppear {
            if isActive { startOrbit() }
        }
        .onChange(of: isActive) { _, active in
            if active { startOrbit() }
        }
    }

    private func startOrbit() {
        guard !reduceMotion else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { angle = 0 }
        DispatchQueue.main.async {
            withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false)) {
                angle = 360
            }
        }
    }
}
