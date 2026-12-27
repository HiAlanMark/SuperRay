import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Device Idiom & Spatial Layout Metrics

enum DeviceLayoutMetrics {
    static var isPadIdiom: Bool {
        #if canImport(UIKit)
        return UIDevice.current.userInterfaceIdiom == .pad
        #else
        return false
        #endif
    }
}

// MARK: - Apple iOS 27 & ChatGPT-Caliber Unified Design System (iPhone / iPhone Duo / iPad / Mac)

enum AppTheme {
    // Strict 4-Tier SF Pro Dynamic Typography
    static let heroTitleFont: Font = .system(.title2, design: .default, weight: .semibold)
    static let cardHeaderFont: Font = .system(.subheadline, design: .default, weight: .semibold)
    static let rowTitleFont: Font = .system(size: 16, weight: .regular)
    static let rowTitleMediumFont: Font = .system(size: 16, weight: .medium)
    static let secondaryValueFont: Font = .system(size: 14, weight: .regular)
    static let metaFont: Font = .system(size: 13, weight: .regular)
    static let tabularMetaFont: Font = .system(size: 13, weight: .medium).monospacedDigit()
    static let tabularSpeedFont: Font = .system(size: 14, weight: .medium).monospacedDigit()

    // Concentric Geometry Tokens (Outer 22pt -> 8pt padding -> Inner 14pt)
    static let cardRadius: CGFloat = 22
    static let innerRadius: CGFloat = 14
    static let iconWellRadius: CGFloat = 8
    static let maxContentWidth: CGFloat = 680
    static let wideMaxContentWidth: CGFloat = 960

    // Unified Cohesive Canvas Palette (Warm Alabaster in Light, ChatGPT Obsidian in Dark)
    static func canvasBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.039, green: 0.039, blue: 0.047) // #0A0A0C
            : Color(red: 0.965, green: 0.967, blue: 0.976) // #F6F7F9
    }

    static func elevatedCardFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.090, green: 0.092, blue: 0.106) // #17171B
            : Color.white
    }

    static func subtleFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.065)
            : Color.black.opacity(0.042)
    }

    static func hairlineColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.085)
            : Color.black.opacity(0.065)
    }

    static func statusColor(for status: SuperRayConnectionStatus) -> Color {
        switch status {
        case .connected:
            return Color.green
        case .connecting, .disconnecting:
            return Color.blue
        case .failed:
            return Color.red
        case .disconnected:
            return Color.secondary.opacity(0.55)
        }
    }
}

// MARK: - Unified Cohesive Page Canvas & Centered Adaptive Scroll Container

struct PureCanvasBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppTheme.canvasBackground(for: colorScheme)
            .ignoresSafeArea()
    }
}

struct CenteredPageScroll<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.isInsideModalOrSubpage) private var isInsideModalOrSubpage
    @State private var viewportWidth: CGFloat = 0
    var topPadding: CGFloat? = nil
    var sectionSpacing: CGFloat = 20
    var bottomPadding: CGFloat = 36
    @ViewBuilder var content: () -> Content

    private var maxPageWidth: CGFloat {
        #if os(macOS)
        return 980
        #else
        if DeviceLayoutMetrics.isPadIdiom {
            // iPad Landscape (>=960pt): spacious 1080pt 2-column stage;
            // iPad Portrait (744-834pt): balanced 720pt centered single-column stage (zero cramped half-columns!).
            return viewportWidth >= 960 ? 1080 : 720
        }
        if verticalSizeClass == .compact {
            // Slab iPhone Landscape: spacious 660pt centered stage so titles & subtitles never truncate
            return 660
        }
        return horizontalSizeClass == .regular ? AppTheme.wideMaxContentWidth : AppTheme.maxContentWidth
        #endif
    }

    private var resolvedBottomPadding: CGFloat {
        #if os(macOS)
        return bottomPadding
        #else
        if isInsideModalOrSubpage {
            return bottomPadding
        }
        if !DeviceLayoutMetrics.isPadIdiom && verticalSizeClass == .compact {
            return max(bottomPadding, 74)
        }
        return max(bottomPadding, 48)
        #endif
    }

    private var horizontalPad: CGFloat {
        #if os(macOS)
        return isInsideModalOrSubpage ? 24 : 28
        #else
        if DeviceLayoutMetrics.isPadIdiom {
            return isInsideModalOrSubpage ? 26 : (viewportWidth >= 960 ? 36 : 32)
        }
        return horizontalSizeClass == .regular ? 24 : (isInsideModalOrSubpage ? 18 : 16)
        #endif
    }

    private var resolvedTopPadding: CGFloat {
        if let topPadding {
            return topPadding
        }
        #if os(macOS)
        return isInsideModalOrSubpage ? 22 : 4
        #else
        if isInsideModalOrSubpage {
            return DeviceLayoutMetrics.isPadIdiom ? 22 : 18
        }
        return DeviceLayoutMetrics.isPadIdiom ? 16 : 12
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: sectionSpacing) {
                content()
            }
            .frame(maxWidth: maxPageWidth, alignment: .leading)
            .padding(.horizontal, horizontalPad)
            .padding(.top, resolvedTopPadding)
            .padding(.bottom, resolvedBottomPadding)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { nextW in
            if abs(viewportWidth - nextW) > 1 {
                viewportWidth = nextW
            }
        }
        .interactiveKeyboardDismissIfSupported()
        #if !os(macOS)
        .background(PureCanvasBackground())
        #endif
    }
}

// MARK: - iPhone Duo / Foldable Crease-Aware & iPad Landscape Dual-Wing Layout

/// Native SwiftUI `Layout` that splits into two equal-width 50/50 wings separated by a
/// dead-center gutter when wide enough (`width >= effectiveThreshold`), and collapses cleanly
/// into a spacious single column on iPhone, Folded Duo, and iPad Portrait.
struct FoldableDualWingLayout: Layout {
    var thresholdWidth: CGFloat = 640
    var creaseGutter: CGFloat = 24
    var verticalSpacing: CGFloat = 20

    private var effectiveThreshold: CGFloat {
        // On iPad (no physical center hinge crease), only split into 2 columns in Landscape (content >= 860pt, ~420pt+ per column)
        // so iPad Portrait (744pt / 820pt) renders a clean, generous, non-truncated single column!
        if DeviceLayoutMetrics.isPadIdiom {
            return max(thresholdWidth, 860)
        }
        return thresholdWidth
    }

    private var effectiveGutter: CGFloat {
        DeviceLayoutMetrics.isPadIdiom ? max(creaseGutter, 26) : creaseGutter
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let totalWidth = proposal.width ?? 393
        guard subviews.count == 2 else {
            var h: CGFloat = 0
            for (idx, sub) in subviews.enumerated() {
                if idx > 0 { h += verticalSpacing }
                h += sub.sizeThatFits(ProposedViewSize(width: totalWidth, height: nil)).height
            }
            return CGSize(width: totalWidth, height: h)
        }

        if totalWidth >= effectiveThreshold {
            let wingWidth = max(120, floor((totalWidth - effectiveGutter) / 2))
            let wingProposal = ProposedViewSize(width: wingWidth, height: nil)
            let leftH = subviews[0].sizeThatFits(wingProposal).height
            let rightH = subviews[1].sizeThatFits(wingProposal).height
            return CGSize(width: totalWidth, height: max(leftH, rightH))
        } else {
            let colProposal = ProposedViewSize(width: totalWidth, height: nil)
            let topH = subviews[0].sizeThatFits(colProposal).height
            let bottomH = subviews[1].sizeThatFits(colProposal).height
            return CGSize(width: totalWidth, height: topH + verticalSpacing + bottomH)
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let totalWidth = bounds.width
        guard subviews.count == 2 else {
            var y = bounds.minY
            for sub in subviews {
                let sz = sub.sizeThatFits(ProposedViewSize(width: totalWidth, height: nil))
                sub.place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: totalWidth, height: sz.height))
                y += sz.height + verticalSpacing
            }
            return
        }

        if totalWidth >= effectiveThreshold {
            let wingWidth = max(120, floor((totalWidth - effectiveGutter) / 2))
            let wingProposal = ProposedViewSize(width: wingWidth, height: nil)
            let leftSz = subviews[0].sizeThatFits(wingProposal)
            let rightSz = subviews[1].sizeThatFits(wingProposal)

            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: wingWidth, height: leftSz.height)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX + wingWidth + effectiveGutter, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: wingWidth, height: rightSz.height)
            )
        } else {
            let colProposal = ProposedViewSize(width: totalWidth, height: nil)
            let topSz = subviews[0].sizeThatFits(colProposal)
            let bottomSz = subviews[1].sizeThatFits(colProposal)

            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: totalWidth, height: topSz.height)
            )
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + topSz.height + verticalSpacing),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: totalWidth, height: bottomSz.height)
            )
        }
    }
}

struct FoldableDualWingSplit<LeftWing: View, RightWing: View>: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    var thresholdWidth: CGFloat = 640
    var creaseGutter: CGFloat = 24
    var verticalSpacing: CGFloat = 20
    @ViewBuilder var leftWing: () -> LeftWing
    @ViewBuilder var rightWing: () -> RightWing

    private var resolvedThresholdWidth: CGFloat {
        #if !os(macOS)
        // On slab iPhones in Landscape (`verticalSizeClass == .compact`), keep a clean centered 660pt single column
        // so rows never compress into 350pt half-columns; Unfolded iPhone Duo (`verticalSizeClass == .regular`),
        // iPad Landscape (`>= 860pt`), and macOS (`>= 640pt`) preserve full 50/50 dual-wing layout.
        if !DeviceLayoutMetrics.isPadIdiom && verticalSizeClass == .compact {
            return 10_000
        }
        #endif
        return thresholdWidth
    }

    var body: some View {
        FoldableDualWingLayout(
            thresholdWidth: resolvedThresholdWidth,
            creaseGutter: creaseGutter,
            verticalSpacing: verticalSpacing
        ) {
            VStack(alignment: .leading, spacing: verticalSpacing) {
                leftWing()
            }
            VStack(alignment: .leading, spacing: verticalSpacing) {
                rightWing()
            }
        }
    }
}

// MARK: - Concentric Surface Group (Replaces Plain Stock UITableView / Form)

struct SurfaceGroup<Content: View>: View {
    var title: String? = nil
    var trailingHeaderText: String? = nil
    var footer: String? = nil
    var contentPadding: EdgeInsets = EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)
    @ViewBuilder var content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if title != nil || trailingHeaderText != nil {
                HStack(alignment: .firstTextBaseline) {
                    if let title {
                        Text(tr(title))
                            .font(AppTheme.metaFont.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let trailingHeaderText {
                        Text(tr(trailingHeaderText))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.horizontal, 6)
            }

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(contentPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                    }
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.035),
                        radius: 14,
                        x: 0,
                        y: 4
                    )
            }

            if let footer, !footer.isEmpty {
                Text(tr(footer))
                    .font(AppTheme.metaFont)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                    .padding(.top, 1)
            }
        }
    }
}

struct SurfaceDivider: View {
    var leadingInset: CGFloat = 42
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(AppTheme.hairlineColor(for: colorScheme))
            .frame(height: 0.65)
            .padding(.leading, leadingInset)
    }
}

// MARK: - ChatGPT-Style Monochrome Tonal Squircle Icon Well

struct TonalIconWell: View {
    let systemImage: String
    var destructive: Bool = false
    var active: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AppTheme.iconWellRadius, style: .continuous)
                .fill(backgroundFill)
                .frame(width: 30, height: 30)

            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(foregroundStyle)
        }
    }

    private var backgroundFill: Color {
        if destructive {
            return Color.red.opacity(0.12)
        }
        if active {
            return Color.primary.opacity(colorScheme == .dark ? 0.92 : 0.88)
        }
        return AppTheme.subtleFill(for: colorScheme)
    }

    private var foregroundStyle: Color {
        if destructive {
            return Color.red
        }
        if active {
            return colorScheme == .dark ? .black : .white
        }
        return .primary.opacity(0.82)
    }
}

// MARK: - Unified Row Primitives (Guaranteed Identical Rhythm & Localization Across All Pages)

struct AppleRowLabel: View {
    let title: String
    let systemImage: String
    var subtitle: String? = nil
    var destructive: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            TonalIconWell(systemImage: systemImage, destructive: destructive)

            VStack(alignment: .leading, spacing: 2) {
                Text(tr(title))
                    .font(AppTheme.rowTitleFont)
                    .foregroundStyle(destructive ? Color.red : Color.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle, !subtitle.isEmpty {
                    Text(tr(subtitle))
                        .font(AppTheme.metaFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct SurfaceNavigationRow<Destination: View>: View {
    let title: String
    let systemImage: String
    var subtitle: String? = nil
    var value: String? = nil
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 12) {
                AppleRowLabel(title: title, systemImage: systemImage, subtitle: subtitle)
                Spacer(minLength: 8)
                if let value, !value.isEmpty {
                    Text(tr(value))
                        .font(AppTheme.secondaryValueFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SurfaceToggleRow: View {
    let title: String
    var systemImage: String? = nil
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            if let systemImage {
                AppleRowLabel(title: title, systemImage: systemImage, subtitle: subtitle)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr(title))
                        .font(AppTheme.rowTitleFont)
                        .foregroundStyle(.primary)
                    if let subtitle, !subtitle.isEmpty {
                        Text(tr(subtitle))
                            .font(AppTheme.metaFont)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 12)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                #if os(macOS)
                .controlSize(.small)
                #endif
        }
        .padding(.vertical, 9)
    }
}

struct SurfaceInputRow: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var monospaced: Bool = false
    var keyboard: AppKeyboardKind = .standard

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 12) {
            Text(tr(title))
                .font(AppTheme.rowTitleFont)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 12)
            #if os(macOS)
            TextField(tr(placeholder), text: $text)
                .textFieldStyle(.plain)
                .font(monospaced ? AppTheme.secondaryValueFont.monospaced() : AppTheme.secondaryValueFont)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(minWidth: 210, maxWidth: 350)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                        }
                )
                .autocorrectionDisabled()
            #else
            TextField(tr(placeholder), text: $text)
                .textFieldStyle(.plain)
                .font(monospaced ? AppTheme.secondaryValueFont.monospaced() : AppTheme.secondaryValueFont)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
                .applyKeyboardKind(keyboard)
                .disableAutocapitalizationIfSupported()
                .autocorrectionDisabled()
            #endif
        }
        .padding(.vertical, 10)
    }
}

// MARK: - Concentric Apple Liquid Glass Segmented Bar (Invariant Width & Zero Font-Weight Drift)

struct GlassSegmentedBar<Option: Hashable>: View {
    struct Item: Identifiable {
        let value: Option
        let title: String
        var systemImage: String? = nil
        var id: Option { value }
    }

    let items: [Item]
    @Binding var selection: Option
    var expandsToFillWidth: Bool = true
    var verticalItemPadding: CGFloat = 7.5
    var fontSize: CGFloat = 13

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = selection == item.value
                Button {
                    guard selection != item.value else { return }
                    HapticsManager.playLightTap()
                    withAnimation(.easeInOut(duration: 0.16)) {
                        selection = item.value
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let icon = item.systemImage {
                            Image(systemName: icon)
                                .font(.system(size: fontSize - 1, weight: .medium))
                        }
                        Text(item.title)
                            .font(.system(size: fontSize, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.80)
                    }
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .padding(.horizontal, expandsToFillWidth ? 8 : 13)
                    .padding(.vertical, verticalItemPadding)
                    .frame(maxWidth: expandsToFillWidth ? .infinity : nil)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.65)
                                }
                                .shadow(
                                    color: Color.black.opacity(colorScheme == .dark ? 0.26 : 0.05),
                                    radius: 4,
                                    x: 0,
                                    y: 1
                                )
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3.5)
        .frame(maxWidth: expandsToFillWidth ? .infinity : nil)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme).opacity(0.65), lineWidth: 0.6)
                }
        )
    }
}

// MARK: - Clean Tabular Latency Pill

struct LatencyIndicatorView: View {
    let node: ServerNode
    let isPinging: Bool

    var body: some View {
        if isPinging {
            ProgressView()
                .controlSize(.small)
        } else if let ms = node.latencyMs {
            HStack(spacing: 5) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                Text("\(ms) ms")
                    .font(AppTheme.tabularMetaFont)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(dotColor.opacity(0.10))
            )
        } else if node.lastTestError != nil {
            Text(tr("超时"))
                .font(AppTheme.metaFont)
                .foregroundStyle(Color.red.opacity(0.85))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.red.opacity(0.10))
                )
        }
    }

    private var dotColor: Color {
        switch node.latencyTier {
        case .fast: return Color.green
        case .medium: return Color.orange
        case .slow: return Color.yellow
        case .failed: return Color.red
        case .untested: return Color.secondary.opacity(0.55)
        }
    }
}

// MARK: - Sculptural Breathing Liquid Orb (Official Super Ray Emblem + Salute Cannon + Failure Pulse)

struct SculpturalLiquidOrb: View {
    let status: SuperRayConnectionStatus
    var failureSequence: Int = 0
    var diameter: CGFloat = 160
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var breathe = false
    @State private var connectingSheenPhase = false
    @State private var causticOrbit: Double = 0
    @State private var saluteProgress: CGFloat = 0
    @State private var isPreIgnitionPoised: Bool = false
    @State private var poisedClimaxBoost: CGFloat = 0.0
    @State private var failureBurstProgress: CGFloat = 0
    @State private var orbCadenceScale: CGFloat = 1.0
    @State private var emblemPopScale: CGFloat = 1.0
    @State private var choreographyTask: Task<Void, Never>?

    private var isActive: Bool { status == .connected }
    private var isFailed: Bool { status == .failed }
    private var isConnecting: Bool { status == .connecting }
    private var isTransitioning: Bool { status == .connecting || status == .disconnecting }
    private var showPoisedCharge: Bool { isConnecting || isPreIgnitionPoised }

    private var rippleOverlayDiameter: CGFloat { diameter * 2.45 }
    private var failureCanvasDiameter: CGFloat { diameter * 2.45 }
    private var subSurfaceCausticDiameter: CGFloat { diameter * 0.76 }
    private var emblemWidth: CGFloat { diameter * 0.52 }

    var body: some View {
        ZStack {
            // Sub-surface soft optical caustic droplet strictly BEHIND the pure clear crystal block
            if isActive || isFailed || isTransitioning || isPreIgnitionPoised {
                Circle()
                    .fill(
                        AngularGradient(
                            gradient: Gradient(colors: subSurfaceCausticColors),
                            center: .center
                        )
                    )
                    .frame(width: subSurfaceCausticDiameter, height: subSurfaceCausticDiameter)
                    .rotationEffect(.degrees(causticOrbit))
                    .blur(radius: diameter * 0.17)
                    .scaleEffect(showPoisedCharge ? 0.88 : (breathe ? 1.06 : 0.94))
                    .opacity(subSurfaceCausticOpacity)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            // Pure, Minimalist Apple `Glass.clear` Crystal Block (Zero inner rings, zero colored borders, zero clutter!)
            Button {
                HapticsManager.playLightTap()
                if (status == .disconnected || status == .failed) && !reduceMotion {
                    enterPoisedConnectingStance()
                }
                action()
            } label: {
                ZStack {
                    if (isTransitioning || isPreIgnitionPoised) && !reduceMotion {
                        crystalSynthesisSheen
                    }

                    SuperRayMarkView(status: status, width: emblemWidth, insideGlassOrb: true)
                        .scaleEffect(emblemPopScale * (isFailed && !reduceMotion ? (breathe ? 1.06 : 0.97) : 1.0))
                }
                .frame(width: diameter, height: diameter)
                #if os(macOS)
                .background {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: colorScheme == .dark
                                    ? [
                                        Color.white.opacity(isActive ? 0.11 : 0.075),
                                        Color.white.opacity(isActive ? 0.045 : 0.030)
                                    ]
                                    : [
                                        Color.white.opacity(0.96),
                                        Color(red: 0.945, green: 0.968, blue: 1.0).opacity(0.90)
                                    ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .glassEffect(.regular.interactive(), in: .circle)
                .overlay {
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: colorScheme == .dark
                                    ? [
                                        Color.white.opacity(isActive ? 0.34 : 0.24),
                                        SuperRayBrandPalette.themeBlueLight.opacity(isActive ? 0.32 : 0.14),
                                        Color.white.opacity(0.10)
                                    ]
                                    : [
                                        Color.white.opacity(0.98),
                                        SuperRayBrandPalette.themeBlueLight.opacity(isActive ? 0.30 : 0.18),
                                        Color.black.opacity(0.08)
                                    ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.25
                        )
                }
                .shadow(
                    color: (isActive ? SuperRayBrandPalette.themeBlueLight : Color.black)
                        .opacity(colorScheme == .dark ? (isActive ? 0.24 : 0.36) : (isActive ? 0.14 : 0.08)),
                    radius: 20,
                    x: 0,
                    y: 7
                )
                #else
                .glassEffect(.clear.interactive(), in: .circle)
                .overlay {
                    if colorScheme == .light {
                        Circle()
                            .strokeBorder(Color.black.opacity(0.045), lineWidth: 0.5)
                    }
                }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.05),
                    radius: 18,
                    x: 0,
                    y: 6
                )
                #endif
                .scaleEffect(orbCadenceScale)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isActive ? tr("断开加密连接") : tr("开启加密连接"))
        }
        // Strictly invariant layout frame (0.0pt X/Y displacement across all states)
        .frame(width: diameter * 1.32, height: diameter * 1.32)
        .overlay {
            ZStack {
                PoisedEnergyChargeHaloView(
                    isActive: showPoisedCharge,
                    climaxBoost: poisedClimaxBoost,
                    diameter: diameter
                )

                SaluteCannonBurstView(progress: saluteProgress)
                    .frame(width: rippleOverlayDiameter, height: rippleOverlayDiameter)

                FailureCrimsonBurstView(progress: failureBurstProgress)
                    .frame(width: failureCanvasDiameter, height: failureCanvasDiameter)
            }
            .allowsHitTesting(false)
        }
        .animation(.smooth(duration: 0.55), value: status)
        .onAppear {
            if status != .disconnected {
                startAmbientAnimations()
            }
            if isConnecting {
                enterPoisedConnectingStance()
                startConnectingSheen()
            } else if isTransitioning {
                startConnectingSheen()
            }
        }
        .onChange(of: status) { oldValue, newValue in
            if oldValue == .disconnected && newValue != .disconnected {
                startAmbientAnimations()
            }
            if newValue == .connecting {
                enterPoisedConnectingStance()
                startConnectingSheen()
            } else if newValue == .disconnecting {
                isPreIgnitionPoised = false
                poisedClimaxBoost = 0.0
                withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                    orbCadenceScale = 1.0
                    emblemPopScale = 1.0
                }
                startConnectingSheen()
            } else if newValue == .disconnected {
                choreographyTask?.cancel()
                isPreIgnitionPoised = false
                poisedClimaxBoost = 0.0
                stopAmbientAnimations()
                withAnimation(.spring(response: 0.36, dampingFraction: 0.80)) {
                    orbCadenceScale = 1.0
                    emblemPopScale = 1.0
                }
            } else {
                stopConnectingSheen()
            }

            if oldValue != .connected && newValue == .connected {
                triggerSaluteCannonChoreography()
            } else if newValue == .failed && oldValue != .failed {
                triggerFailedCrimsonChoreography()
            }
        }
        .onChange(of: failureSequence) { oldSeq, newSeq in
            if newSeq != oldSeq && status == .failed {
                triggerFailedCrimsonChoreography()
            }
        }
    }

    private var crystalSynthesisSheen: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [
                        .clear,
                        Color.white.opacity(colorScheme == .dark ? 0.18 : 0.38),
                        SuperRayBrandPalette.geminiCornflower.opacity(colorScheme == .dark ? 0.18 : 0.22),
                        .clear,
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: diameter * 0.52, height: diameter * 1.5)
            .rotationEffect(.degrees(32))
            .offset(x: connectingSheenPhase ? diameter * 0.95 : -diameter * 0.95)
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
            .allowsHitTesting(false)
    }

    private var subSurfaceCausticOpacity: Double {
        if showPoisedCharge {
            return colorScheme == .dark ? 0.42 : 0.26
        }
        switch status {
        case .connected:
            return colorScheme == .dark ? 0.30 : 0.16
        case .connecting, .disconnecting:
            return colorScheme == .dark ? 0.26 : 0.15
        case .failed:
            return colorScheme == .dark ? 0.32 : 0.16
        case .disconnected:
            return 0.0
        }
    }

    private var subSurfaceCausticColors: [Color] {
        if isFailed {
            return [
                SuperRayBrandPalette.failureCrimson,
                SuperRayBrandPalette.failureCoral,
                SuperRayBrandPalette.failureCrimson,
            ]
        }
        return [
            SuperRayBrandPalette.geminiSapphire,
            SuperRayBrandPalette.geminiCornflower,
            SuperRayBrandPalette.geminiIndigo,
            SuperRayBrandPalette.geminiViolet,
            SuperRayBrandPalette.geminiRose,
            SuperRayBrandPalette.geminiSapphire,
        ]
    }

    // MARK: - Choreography Triggers

    private func enterPoisedConnectingStance() {
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            orbCadenceScale = 0.955
            emblemPopScale = 0.935
        }
    }

    private func startAmbientAnimations() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 4.2).repeatForever(autoreverses: true)) {
            breathe = true
        }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { causticOrbit = 0 }
        DispatchQueue.main.async {
            guard self.status != .disconnected || self.isPreIgnitionPoised else { return }
            withAnimation(.linear(duration: 14.0).repeatForever(autoreverses: false)) {
                causticOrbit = 360
            }
        }
    }

    private func stopAmbientAnimations() {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            breathe = false
            causticOrbit = 0
            connectingSheenPhase = false
        }
    }

    private func stopConnectingSheen() {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            connectingSheenPhase = false
        }
    }

    private func startConnectingSheen() {
        guard !reduceMotion else { return }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { connectingSheenPhase = false }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: false)) {
                connectingSheenPhase = true
            }
        }
    }

    private func triggerSaluteCannonChoreography() {
        if reduceMotion {
            HapticsManager.playConnectSuccess()
            orbCadenceScale = 1.0
            emblemPopScale = 1.0
            return
        }

        choreographyTask?.cancel()
        choreographyTask = Task { @MainActor in
            var prepTx = Transaction()
            prepTx.disablesAnimations = true
            withTransaction(prepTx) {
                saluteProgress = 0.0
                isPreIgnitionPoised = true
            }

            // Subtle, gentle poised micro-compression -> delicate "小惊喜" stardust & whisper ripple bloom!
            withAnimation(.easeOut(duration: 0.14)) {
                poisedClimaxBoost = 1.0
                orbCadenceScale = 0.94
                emblemPopScale = 0.91
            }

            try? await Task.sleep(nanoseconds: 145_000_000)
            guard !Task.isCancelled else { return }

            HapticsManager.playConnectSuccess()

            var blastTx = Transaction()
            blastTx.disablesAnimations = true
            withTransaction(blastTx) {
                isPreIgnitionPoised = false
                poisedClimaxBoost = 0.0
                saluteProgress = 0.004
            }

            withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) {
                orbCadenceScale = 1.035
                emblemPopScale = 1.07
            }
            withAnimation(.linear(duration: 1.24)) {
                saluteProgress = 1.0
            }

            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.44, dampingFraction: 0.80)) {
                orbCadenceScale = 1.0
                emblemPopScale = 1.0
            }

            try? await Task.sleep(nanoseconds: 1_080_000_000)
            guard !Task.isCancelled else { return }

            var endTx = Transaction()
            endTx.disablesAnimations = true
            withTransaction(endTx) {
                saluteProgress = 0.0
            }
        }
    }

    private func triggerFailedCrimsonChoreography() {
        HapticsManager.playConnectFailure()
        guard !reduceMotion else { return }

        choreographyTask?.cancel()
        var resetTx = Transaction()
        resetTx.disablesAnimations = true
        withTransaction(resetTx) {
            isPreIgnitionPoised = false
            poisedClimaxBoost = 0.0
            saluteProgress = 0
            failureBurstProgress = 0.003
            orbCadenceScale = 1.0
            emblemPopScale = 0.88
        }

        withAnimation(.spring(response: 0.25, dampingFraction: 0.48)) {
            emblemPopScale = 1.26
        }
        withAnimation(.easeOut(duration: 0.88)) {
            failureBurstProgress = 1.0
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            withAnimation(.spring(response: 0.50, dampingFraction: 0.68)) {
                emblemPopScale = 1.0
            }
        }
    }
}

// MARK: - Subtle Apple System Toast Pill

struct FloatingGlassBanner: View {
    let notice: AppStore.BannerNotice

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: iconName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(iconColor)
            Text(tr(notice.title))
                .font(AppTheme.metaFont.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
    }

    private var iconName: String {
        switch notice.tone {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .error: return "exclamationmark.circle.fill"
        }
    }

    private var iconColor: Color {
        switch notice.tone {
        case .info: return .secondary
        case .success: return Color.green
        case .error: return Color.red
        }
    }
}

// MARK: - High-Precision Uniform 3:2 Country & Region Flag Badge

struct RegionFlagBadge: View {
    let code: String
    var width: CGFloat = 30
    var height: CGFloat = 20
    var cornerRadius: CGFloat = 4.5

    @Environment(\.colorScheme) private var colorScheme

    private var canonicalCode: String {
        GeoIPRegionCatalog.canonicalCode(code)
    }

    private var assetName: String {
        "flag_\(canonicalCode.lowercased())"
    }

    var body: some View {
        Group {
            if GeoIPRegionCatalog.item(for: canonicalCode) != nil {
                Image(assetName)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .frame(width: width, height: height)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                Color.primary.opacity(colorScheme == .dark ? 0.24 : 0.14),
                                lineWidth: 0.65
                            )
                    }
                    .shadow(
                        color: Color.black.opacity(colorScheme == .dark ? 0.20 : 0.05),
                        radius: 1.2,
                        x: 0,
                        y: 0.5
                    )
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                        .frame(width: width, height: height)
                        .overlay {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(
                                    Color.primary.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                    lineWidth: 0.6
                                )
                        }
                    Text(canonicalCode.isEmpty ? "—" : String(canonicalCode.prefix(3)))
                        .font(.system(size: max(8.5, height * 0.46), weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(width: width, height: height)
        .fixedSize()
        .accessibilityHidden(true)
    }
}
