import CoreImage
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Cross-Platform QR Code Image Decoder (For Drag & Drop and Image Import)

public enum QRImageDecodeHelper {
    public static func decodePayloads(from imageData: Data) -> [String] {
        guard let ciImage = CIImage(data: imageData) else { return [] }
        let context = CIContext()
        guard let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: context,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        ) else {
            return []
        }
        let features = detector.features(in: ciImage)
        return features.compactMap { ($0 as? CIQRCodeFeature)?.messageString?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - Cross-Platform Clipboard & System Integration (iOS / iPadOS / iPhone Duo / macOS)

public enum PlatformClipboard {
    public static func getString() -> String? {
        #if canImport(UIKit)
        return UIPasteboard.general.string
        #elseif canImport(AppKit)
        return NSPasteboard.general.string(forType: .string)
        #else
        return nil
        #endif
    }

    public static func setString(_ value: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        #endif
    }
}

@MainActor
public enum HapticsManager {
    public static func playLightTap() {
        #if canImport(UIKit)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
        #elseif canImport(AppKit)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        #endif
    }

    public static func playConnectSuccess() {
        #if canImport(UIKit)
        // Rhythmic 3-beat charge ("咚 · 咚 · 咚") followed by Party Salute Cannon Blast ("哐当/啪！")
        let medium = UIImpactFeedbackGenerator(style: .medium)
        let rigid = UIImpactFeedbackGenerator(style: .rigid)
        let heavy = UIImpactFeedbackGenerator(style: .heavy)
        let notify = UINotificationFeedbackGenerator()
        medium.prepare()
        rigid.prepare()
        heavy.prepare()
        notify.prepare()

        // Beat 1 (0ms)
        medium.impactOccurred(intensity: 0.62)
        // Beat 2 (110ms)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
            rigid.impactOccurred(intensity: 0.80)
        }
        // Beat 3 (215ms)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.215) {
            rigid.impactOccurred(intensity: 0.95)
        }
        // Salute Cannon Blast! (320ms)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            heavy.impactOccurred(intensity: 1.0)
            notify.notificationOccurred(.success)
        }
        #elseif canImport(AppKit)
        let performer = NSHapticFeedbackManager.defaultPerformer
        performer.perform(.alignment, performanceTime: .now)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
            performer.perform(.alignment, performanceTime: .now)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.215) {
            performer.perform(.alignment, performanceTime: .now)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            performer.perform(.levelChange, performanceTime: .now)
        }
        #endif
    }

    public static func playConnectFailure() {
        #if canImport(UIKit)
        let notify = UINotificationFeedbackGenerator()
        notify.prepare()
        notify.notificationOccurred(.error)
        let heavy = UIImpactFeedbackGenerator(style: .heavy)
        heavy.prepare()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            heavy.impactOccurred(intensity: 1.0)
        }
        #elseif canImport(AppKit)
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        #endif
    }
}

public enum AppKeyboardKind: Sendable {
    case standard
    case url
    case number
}

private struct InsideModalOrSubpageKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var isInsideModalOrSubpage: Bool {
        get { self[InsideModalOrSubpageKey.self] }
        set { self[InsideModalOrSubpageKey.self] = newValue }
    }
}

public enum AppToolbarPlacement {
    public static var trailing: ToolbarItemPlacement {
        #if os(iOS)
        return .topBarTrailing
        #else
        return .primaryAction
        #endif
    }

    public static var leading: ToolbarItemPlacement {
        #if os(iOS)
        return .topBarLeading
        #else
        return .navigation
        #endif
    }
}

extension View {
    @ViewBuilder
    func inlineNavigationBarIfSupported() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Sets navigation bar title on iOS/iPadOS while keeping macOS root pages free of top system titlebar text.
    @ViewBuilder
    func rootPageTitle(_ key: String) -> some View {
        #if os(iOS)
        self.navigationTitle(tr(key))
        #else
        self
        #endif
    }

    @ViewBuilder
    func disableAutocapitalizationIfSupported() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never)
        #else
        self
        #endif
    }

    @ViewBuilder
    func applyKeyboardKind(_ kind: AppKeyboardKind) -> some View {
        #if os(iOS)
        switch kind {
        case .standard:
            self
        case .url:
            self.keyboardType(.URL)
        case .number:
            self.keyboardType(.numberPad)
        }
        #else
        self
        #endif
    }

    @ViewBuilder
    func interactiveKeyboardDismissIfSupported() -> some View {
        #if os(iOS)
        self.scrollDismissesKeyboard(.interactively)
        #else
        self
        #endif
    }

    @ViewBuilder
    func adaptiveSheetFrame(
        minWidth: CGFloat = 500,
        idealWidth: CGFloat = 560,
        minHeight: CGFloat = 460,
        idealHeight: CGFloat = 560
    ) -> some View {
        #if os(macOS)
        self.frame(
            minWidth: minWidth,
            idealWidth: idealWidth,
            minHeight: minHeight,
            idealHeight: idealHeight
        )
        #else
        self
        #endif
    }

    /// Applies Apple trackpad / Magic Keyboard magnetic pointer highlight on iPadOS while keeping macOS & iOS clean.
    @ViewBuilder
    func adaptivePointerHover() -> some View {
        #if os(iOS)
        self.hoverEffect(.highlight)
        #else
        self
        #endif
    }

    /// Strips native AppKit popup button bezel & dropdown chevron on macOS custom icon menus.
    @ViewBuilder
    func cleanBorderlessMenu() -> some View {
        #if os(macOS)
        self
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
        #else
        self
        #endif
    }

    /// Unified subpage header: native inline navigation bar on iOS/iPadOS;
    /// clean in-page `< 返回` header bar on frameless macOS so `NavigationStack` never injects a colliding NSToolbar.
    @ViewBuilder
    func subpageHeader<Trailing: View>(
        _ title: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        #if os(macOS)
        MacInPageSubpageContainer(title: title, content: { self.environment(\.isInsideModalOrSubpage, true) }, trailing: trailing)
        #else
        self
            .environment(\.isInsideModalOrSubpage, true)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    trailing()
                }
            }
        #endif
    }

    @ViewBuilder
    func subpageHeader(_ title: String) -> some View {
        #if os(macOS)
        MacInPageSubpageContainer(title: title, content: { self.environment(\.isInsideModalOrSubpage, true) }, trailing: { EmptyView() })
        #else
        self
            .environment(\.isInsideModalOrSubpage, true)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: - Cross-Platform Standard Stepper Control (Crisp Tactile Pill on macOS, Native Stepper on iOS)

struct AdaptiveStepperRowControl: View {
    let displayValue: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        #if os(macOS)
        HStack(spacing: 0) {
            Button {
                if value > range.lowerBound {
                    HapticsManager.playLightTap()
                    value -= 1
                }
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(value > range.lowerBound ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: 30, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(value <= range.lowerBound)

            Rectangle()
                .fill(AppTheme.hairlineColor(for: colorScheme))
                .frame(width: 0.75, height: 18)

            Text(displayValue)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(.primary)
                .padding(.horizontal, 12)
                .frame(minWidth: 58, minHeight: 28)

            Rectangle()
                .fill(AppTheme.hairlineColor(for: colorScheme))
                .frame(width: 0.75, height: 18)

            Button {
                if value < range.upperBound {
                    HapticsManager.playLightTap()
                    value += 1
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(value < range.upperBound ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: 30, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(value >= range.upperBound)
        }
        .background(
            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                .fill(AppTheme.subtleFill(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                }
        )
        #else
        Stepper(displayValue, value: $value, in: range)
            .font(AppTheme.secondaryValueFont.monospacedDigit())
        #endif
    }
}

// MARK: - Cross-Platform Modal Sheet Scaffold (Native NavigationStack+Toolbar on iOS; Standard HIG Sheet Header/Footer on macOS)

struct AdaptiveModalSheet<Content: View>: View {
    let title: String
    var cancelTitle: String? = nil
    var onCancel: (() -> Void)? = nil
    var confirmTitle: String? = nil
    var isConfirmDisabled: Bool = false
    var isConfirmLoading: Bool = false
    var onConfirm: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            // Standard macOS Pinned Sheet Header
            HStack(spacing: 12) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 12)

                if let closeAction = onCancel ?? (confirmTitle != nil ? onConfirm : nil) {
                    Button {
                        if !isConfirmLoading {
                            closeAction()
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 26, height: 26)
                            .background(
                                Circle()
                                    .fill(AppTheme.subtleFill(for: colorScheme))
                                    .overlay {
                                        Circle()
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.75)
                                    }
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isConfirmLoading)
                }
            }
            .padding(.horizontal, 24)
            .frame(height: 52)
            .background(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.55 : 0.75))

            SurfaceDivider(leadingInset: 0)

            // Scrollable / Flexible Sheet Body
            content()
                .environment(\.isInsideModalOrSubpage, true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Standard macOS Bottom Dialog Action Bar (Esc / Return Shortcuts + Crisp Visible Buttons)
            if (cancelTitle != nil && onCancel != nil) || (confirmTitle != nil && onConfirm != nil) {
                SurfaceDivider(leadingInset: 0)

                HStack(spacing: 10) {
                    Spacer(minLength: 12)

                    if let cancelTitle, let onCancel {
                        Button {
                            onCancel()
                        } label: {
                            Text(cancelTitle)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 16)
                                .frame(height: 32)
                                .background(
                                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.9)
                                        }
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(isConfirmLoading)
                        .keyboardShortcut(.cancelAction)
                    }

                    if let confirmTitle, let onConfirm {
                        let effectivelyDisabled = isConfirmDisabled || isConfirmLoading
                        Button {
                            onConfirm()
                        } label: {
                            HStack(spacing: 7) {
                                if isConfirmLoading {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                                Text(confirmTitle)
                                    .font(.system(size: 13.5, weight: .semibold))
                            }
                            .foregroundStyle(
                                effectivelyDisabled
                                    ? Color.secondary.opacity(0.65)
                                    : Color.white
                            )
                            .padding(.horizontal, 18)
                            .frame(height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                    .fill(
                                        effectivelyDisabled
                                            ? AppTheme.subtleFill(for: colorScheme)
                                            : SuperRayBrandPalette.themeBlueLight
                                    )
                                    .overlay {
                                        if effectivelyDisabled {
                                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                                        }
                                    }
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(effectivelyDisabled)
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.horizontal, 24)
                .frame(height: 56)
                .background(AppTheme.elevatedCardFill(for: colorScheme).opacity(colorScheme == .dark ? 0.65 : 0.85))
            }
        }
        .background(PureCanvasBackground())
        #else
        NavigationStack {
            content()
                .environment(\.isInsideModalOrSubpage, true)
                .navigationTitle(title)
                .inlineNavigationBarIfSupported()
                .toolbar {
                    if let cancelTitle, let onCancel {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(cancelTitle) {
                                onCancel()
                            }
                            .disabled(isConfirmLoading)
                        }
                    }
                    if let confirmTitle, let onConfirm {
                        ToolbarItem(placement: .confirmationAction) {
                            Button {
                                onConfirm()
                            } label: {
                                if isConfirmLoading {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Text(confirmTitle)
                                        .fontWeight(.semibold)
                                }
                            }
                            .disabled(isConfirmDisabled || isConfirmLoading)
                        }
                    }
                }
        }
        #endif
    }
}

#if os(macOS)
// MARK: - Native AppKit NSMenu Trigger with 100% Pure SwiftUI Button Visuals (Zero NSPopUpButton Clipping / Invisible Foregrounds)

struct MacPopupMenuEntry {
    enum Kind {
        case action(
            title: String,
            systemImage: String?,
            isChecked: Bool,
            isDestructive: Bool,
            handler: () -> Void
        )
        case separator
    }

    let kind: Kind

    static func item(
        _ title: String,
        systemImage: String? = nil,
        isChecked: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> MacPopupMenuEntry {
        MacPopupMenuEntry(
            kind: .action(
                title: title,
                systemImage: systemImage,
                isChecked: isChecked,
                isDestructive: isDestructive,
                handler: action
            )
        )
    }

    static var divider: MacPopupMenuEntry {
        MacPopupMenuEntry(kind: .separator)
    }
}

private final class MacMenuTargetBox: NSObject {
    let handler: () -> Void

    init(handler: @escaping () -> Void) {
        self.handler = handler
    }

    @objc func invoke(_ sender: Any?) {
        handler()
    }
}

private final class MacMenuAnchorNSView: NSView {
    private var retainedTargets: [MacMenuTargetBox] = []

    func presentMenu(entries: [MacPopupMenuEntry]) {
        retainedTargets.removeAll()
        let menu = NSMenu()
        menu.autoenablesItems = false

        for entry in entries {
            switch entry.kind {
            case .separator:
                menu.addItem(.separator())
            case let .action(title, systemImage, isChecked, isDestructive, handler):
                let box = MacMenuTargetBox(handler: handler)
                retainedTargets.append(box)

                let menuItem = NSMenuItem(title: title, action: #selector(MacMenuTargetBox.invoke(_:)), keyEquivalent: "")
                menuItem.target = box
                menuItem.isEnabled = true
                menuItem.state = isChecked ? .on : .off

                if let systemImage,
                   let img = NSImage(systemSymbolName: systemImage, accessibilityDescription: title) {
                    let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
                    if let configured = img.withSymbolConfiguration(cfg) {
                        if isDestructive {
                            let tinted = configured.copy() as? NSImage ?? configured
                            tinted.isTemplate = false
                            let repSize = tinted.size
                            let colored = NSImage(size: repSize, flipped: false) { rect in
                                configured.draw(in: rect)
                                NSColor.systemRed.set()
                                rect.fill(using: .sourceAtop)
                                return true
                            }
                            menuItem.image = colored
                        } else {
                            configured.isTemplate = true
                            menuItem.image = configured
                        }
                    } else {
                        menuItem.image = img
                    }
                }

                if isDestructive {
                    menuItem.attributedTitle = NSAttributedString(
                        string: title,
                        attributes: [
                            .foregroundColor: NSColor.systemRed,
                            .font: NSFont.menuFont(ofSize: 0)
                        ]
                    )
                }

                menu.addItem(menuItem)
            }
        }

        let origin = NSPoint(x: 0, y: bounds.height + 4)
        menu.popUp(positioning: nil, at: origin, in: self)
    }
}

private struct MacMenuAnchorRepresentable: NSViewRepresentable {
    @Binding var anchorRef: MacMenuAnchorNSView?

    func makeNSView(context: Context) -> MacMenuAnchorNSView {
        let view = MacMenuAnchorNSView()
        DispatchQueue.main.async {
            self.anchorRef = view
        }
        return view
    }

    func updateNSView(_ nsView: MacMenuAnchorNSView, context: Context) {
        if anchorRef !== nsView {
            DispatchQueue.main.async {
                self.anchorRef = nsView
            }
        }
    }
}

struct MacNativeMenuButton<Label: View>: View {
    let entries: () -> [MacPopupMenuEntry]
    @ViewBuilder var label: () -> Label

    @State private var anchorView: MacMenuAnchorNSView?

    var body: some View {
        Button {
            anchorView?.presentMenu(entries: entries())
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .background(MacMenuAnchorRepresentable(anchorRef: $anchorView))
    }
}

private struct MacInPageSubpageContainer<Content: View, Trailing: View>: View {
    let title: String
    let content: Content
    let trailing: Trailing

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        @ViewBuilder content: () -> Content,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.content = content()
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(tr("返回"))
                            .font(.system(size: 13.5, weight: .medium))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                colorScheme == .dark
                                    ? Color.white.opacity(0.08)
                                    : Color.black.opacity(0.05)
                            )
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Text(title)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 12)

                HStack(spacing: 8) {
                    trailing
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 980)
            .padding(.horizontal, 28)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity)

            content
        }
        .navigationBarBackButtonHidden(true)
    }
}
#endif
