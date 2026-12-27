import SwiftUI

// MARK: - Bespoke Frameless Apple Liquid Glass Purchase & Authorization Showcase Modal

struct AppStoreLicenseGateSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme

    private var licenseState: AppStorePurchaseAuthorizationState {
        store.licenseManager.state
    }

    private var isVerifiedReceipt: Bool {
        licenseState.isVerifiedAppStoreReceipt
    }

    private var isTampered: Bool {
        if case .invalidOrTamperedReceipt = licenseState { return true }
        return false
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ambientGlassBackdrop

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 20) {
                    heroSculpturalStage
                        .padding(.top, 14)

                    bentoFeatureAndStatusCard

                    ctaActionStack
                }
                .padding(.horizontal, 26)
                .padding(.top, 16)
                .padding(.bottom, 22)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }

            // Floating Frosted Close Orb (No Clunky Top Navigation Bar)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(
                        Circle()
                            .fill(
                                colorScheme == .dark
                                    ? Color.white.opacity(0.09)
                                    : Color.black.opacity(0.055)
                            )
                            .overlay {
                                Circle()
                                    .strokeBorder(
                                        colorScheme == .dark
                                            ? Color.white.opacity(0.12)
                                            : Color.black.opacity(0.06),
                                        lineWidth: 0.65
                                    )
                            }
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .padding(.top, 16)
            .padding(.trailing, 18)
            .accessibilityLabel(tr("关闭"))
        }
        #if os(macOS)
        .frame(width: 472, height: 558)
        #else
        .presentationDetents([.large])
        .presentationCornerRadius(30)
        #endif
    }

    // MARK: - Ambient Aurora Liquid Glass Canvas

    private var ambientGlassBackdrop: some View {
        ZStack {
            (colorScheme == .dark
                ? Color(red: 0.055, green: 0.062, blue: 0.088)
                : Color(red: 0.962, green: 0.970, blue: 0.988))
                .ignoresSafeArea()

            // Soft Top Halo Pools
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(
                            (isTampered ? SuperRayBrandPalette.failureCrimson : SuperRayBrandPalette.themeBlueLight)
                                .opacity(colorScheme == .dark ? 0.22 : 0.13)
                        )
                        .frame(width: 280, height: 280)
                        .blur(radius: 68)
                        .position(x: geo.size.width * 0.5, y: 42)

                    Circle()
                        .fill(
                            SuperRayBrandPalette.geminiIndigo
                                .opacity(colorScheme == .dark ? 0.15 : 0.08)
                        )
                        .frame(width: 220, height: 220)
                        .blur(radius: 60)
                        .position(x: geo.size.width * 0.78, y: 110)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    // MARK: - 1. Hero Sculptural Icon Pedestal & Editorial Title

    private var heroSculpturalStage: some View {
        VStack(spacing: 13) {
            // Concentric Glass Pedestal Ring + Official App Icon
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: colorScheme == .dark
                                ? [Color.white.opacity(0.10), Color.white.opacity(0.03)]
                                : [Color.white.opacity(0.92), Color.white.opacity(0.55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 92, height: 92)
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(colorScheme == .dark ? 0.26 : 0.85),
                                        Color.primary.opacity(0.06),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.9
                            )
                    }
                    .shadow(
                        color: SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.22 : 0.12),
                        radius: 18,
                        x: 0,
                        y: 8
                    )

                Image(store.preferences.selectedIcon.previewAssetName(for: colorScheme))
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.12), radius: 8, x: 0, y: 4)
            }

            // Jewel-like Status Capsule
            HStack(spacing: 5.5) {
                Image(systemName: statusBadgeIcon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(statusBadgeLabel)
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(statusAccentColor)
            .padding(.horizontal, 11)
            .padding(.vertical, 4.5)
            .background(
                Capsule(style: .continuous)
                    .fill(statusAccentColor.opacity(colorScheme == .dark ? 0.16 : 0.11))
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(statusAccentColor.opacity(0.28), lineWidth: 0.7)
                    }
            )

            // Brand Wordmark & Clean Editorial Headline
            VStack(spacing: 6) {
                Text(headlineTitle)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)

                Text(tr("一次付费买断 · 无任何订阅内购 · 纯本地零隐私收集"))
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    // MARK: - 2. Luminous 3-Pillar Apple Bento Highlight & Live Receipt Card

    private var bentoFeatureAndStatusCard: some View {
        VStack(spacing: 0) {
            bentoFeatureRow(
                icon: "laptopcomputer.and.iphone",
                tint: SuperRayBrandPalette.themeBlueLight,
                title: tr("一处购买，四端通用"),
                subtitle: tr("同一 Apple ID 自动解锁 iPhone、iPad 与 Mac（最多 10 台设备）")
            )

            bentoHairline

            bentoFeatureRow(
                icon: "bolt.horizontal.circle.fill",
                tint: SuperRayBrandPalette.geminiIndigo,
                title: tr("全协议支持与专业诊断工具箱"),
                subtitle: tr("多节点并发负载均衡、智能 GeoIP 分流与五合一诊断套件")
            )

            bentoHairline

            bentoFeatureRow(
                icon: receiptRowIcon,
                tint: receiptRowTint,
                title: receiptRowTitle,
                subtitle: receiptRowSubtitle
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    colorScheme == .dark
                        ? Color.white.opacity(0.055)
                        : Color.white.opacity(0.88)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color.white.opacity(0.16), Color.white.opacity(0.05)]
                                    : [Color.black.opacity(0.07), Color.black.opacity(0.04)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.045),
                    radius: 14,
                    x: 0,
                    y: 5
                )
        )
    }

    private var bentoHairline: some View {
        Rectangle()
            .fill(AppTheme.hairlineColor(for: colorScheme))
            .frame(height: 0.65)
            .padding(.leading, 48)
    }

    private func bentoFeatureRow(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String
    ) -> some View {
        HStack(alignment: .center, spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(colorScheme == .dark ? 0.18 : 0.11))
                    .frame(width: 35, height: 35)
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(tint.opacity(0.22), lineWidth: 0.65)
                    }

                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .fixedSize()

            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 11)
    }

    // MARK: - 3. Refined Apple Storefront CTA Dock

    private var ctaActionStack: some View {
        VStack(spacing: 10) {
            if isVerifiedReceipt {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 14.5, weight: .semibold))
                        Text(tr("正版授权已激活 · 开始使用"))
                            .font(.system(size: 14.5, weight: .semibold))
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(specularPrimaryButtonBackground(tint: Color.green))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                // Primary Hero Purchase Button
                Button {
                    openURL(SuperRayConstants.appStorePurchaseURL)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 14.5, weight: .semibold))
                        Text(tr("前往 App Store 购买正版"))
                            .font(.system(size: 14.5, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11.5, weight: .bold))
                            .opacity(0.85)
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(specularPrimaryButtonBackground(tint: SuperRayBrandPalette.themeBlueLight))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            // Secondary Frosted Receipt Refresh / Restore Button
            Button {
                Task {
                    let ok = await store.refreshAppStorePurchaseReceipt()
                    if ok && store.licenseManager.state.isVerifiedAppStoreReceipt {
                        dismiss()
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    if store.licenseManager.isRefreshingReceipt {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    Text(
                        store.licenseManager.isRefreshingReceipt
                            ? tr("正在向 Apple 核验购买凭证…")
                            : tr("已购买？刷新并恢复购买凭证")
                    )
                    .font(.system(size: 13.5, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
                }
                .foregroundStyle(.primary.opacity(0.88))
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.065)
                                : Color.white.opacity(0.82)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(
                                    colorScheme == .dark
                                        ? Color.white.opacity(0.13)
                                        : Color.black.opacity(0.08),
                                    lineWidth: 0.8
                                )
                        }
                )
                .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(store.licenseManager.isRefreshingReceipt)

            // Whisper-Quiet Single-Line Developer Preview Bar (Hidden in App Store Release Archives)
            if store.licenseManager.isOwnerDevelopmentBuild {
                Button {
                    let next = !store.licenseManager.simulateUnlicensedInDevMode
                    store.setDeveloperSimulateUnlicensed(next)
                    if !next {
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: store.licenseManager.simulateUnlicensedInDevMode ? "checkmark.circle" : "eye")
                            .font(.system(size: 11, weight: .medium))
                        Text(
                            store.licenseManager.simulateUnlicensedInDevMode
                                ? tr("退出「未购买拦截」预览并恢复正常使用")
                                : tr("开发者预览：点击切换至「未购买拦截」状态")
                        )
                        .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.subtleFill(for: colorScheme))
                    )
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }

    private func specularPrimaryButtonBackground(tint: Color) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        tint,
                        tint.opacity(0.86),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.32),
                                Color.white.opacity(0.05),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
            }
            .shadow(
                color: tint.opacity(colorScheme == .dark ? 0.34 : 0.24),
                radius: 10,
                x: 0,
                y: 4
            )
    }

    // MARK: - Dynamic Copy & Visual Tokens

    private var headlineTitle: String {
        switch licenseState {
        case .verifiedPaidPurchase:
            return tr("SuperRay 正版授权已激活")
        case .developerBuildAuthorized:
            return tr("SuperRay 全平台专业版")
        case .invalidOrTamperedReceipt:
            return tr("请从 App Store 获取官方正版")
        case .unpurchased, .checking:
            return tr("解锁 SuperRay 完整专业版")
        }
    }

    private var statusBadgeIcon: String {
        switch licenseState {
        case .verifiedPaidPurchase: return "checkmark.seal.fill"
        case .developerBuildAuthorized: return "sparkles"
        case .invalidOrTamperedReceipt: return "exclamationmark.shield.fill"
        case .unpurchased: return "lock.fill"
        case .checking: return "hourglass"
        }
    }

    private var statusBadgeLabel: String {
        switch licenseState {
        case .verifiedPaidPurchase:
            return tr("已激活终身买断正版")
        case .developerBuildAuthorized:
            return tr("开发调试模式 · 上架自动启用强校验")
        case .invalidOrTamperedReceipt:
            return tr("购买凭证签名或设备不匹配")
        case .unpurchased:
            return tr("需验证 App Store 购买授权")
        case .checking:
            return tr("正在校验购买凭证…")
        }
    }

    private var statusAccentColor: Color {
        switch licenseState {
        case .verifiedPaidPurchase:
            return .green
        case .developerBuildAuthorized:
            return SuperRayBrandPalette.themeBlueLight
        case .invalidOrTamperedReceipt:
            return SuperRayBrandPalette.failureCrimson
        case .unpurchased:
            return Color.orange
        case .checking:
            return .secondary
        }
    }

    private var receiptRowIcon: String {
        switch licenseState {
        case .verifiedPaidPurchase: return "checkmark.shield.fill"
        case .invalidOrTamperedReceipt: return "xmark.shield.fill"
        default: return "key.radiowaves.forward.fill"
        }
    }

    private var receiptRowTint: Color {
        switch licenseState {
        case .verifiedPaidPurchase: return .green
        case .invalidOrTamperedReceipt: return SuperRayBrandPalette.failureCrimson
        default: return .teal
        }
    }

    private var receiptRowTitle: String {
        switch licenseState {
        case .verifiedPaidPurchase:
            return tr("已通过 Apple 硬件级正版签名核验")
        case .invalidOrTamperedReceipt:
            return tr("未通过本机硬件与数字签名核验")
        default:
            return tr("Apple StoreKit 2 硬件级离线验签")
        }
    }

    private var receiptRowSubtitle: String {
        switch licenseState {
        case let .verifiedPaidPurchase(envLabel, originalVer, purchaseDate, _):
            return "\(envLabel) · v\(originalVer) · \(purchaseDate.formatted(date: .abbreviated, time: .omitted))"
        case let .invalidOrTamperedReceipt(reason):
            return reason
        case .developerBuildAuthorized:
            return tr("后台静默定时复核 · 单次购买支持最多 10 台个人设备")
        case .unpurchased:
            return tr("本机暂未检出购买凭证 · 单次购买支持最多 10 台个人设备")
        case .checking:
            return tr("正在读取本机 AppTransaction 加密凭证…")
        }
    }
}

// MARK: - Compact Settings Card for Viewing & Testing App Store License Status

struct AppStoreLicenseSettingsCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    private var licenseState: AppStorePurchaseAuthorizationState {
        store.licenseManager.state
    }

    var body: some View {
        SurfaceGroup(
            title: "App Store 正版授权",
            footer: "基于 Apple StoreKit 2 硬件级数字签名与后台静默复核验证授权，单次购买支持同一账号下最多 10 台个人设备。"
        ) {
            Button {
                store.showingLicenseGateSheet = true
            } label: {
                HStack(spacing: 12) {
                    TonalIconWell(
                        systemImage: badgeIcon,
                        destructive: !licenseState.isAuthorizedToUseCore && licenseState != .checking,
                        active: licenseState.isAuthorizedToUseCore
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("正版购买凭证状态"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)

                        Text(subtitleText)
                            .font(AppTheme.metaFont)
                            .foregroundStyle(
                                licenseState.isAuthorizedToUseCore ? Color.secondary : Color.orange
                            )
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    Text(pillLabel)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(pillColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(pillColor.opacity(0.13)))

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 10.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if store.licenseManager.isOwnerDevelopmentBuild {
                SurfaceDivider()

                SurfaceToggleRow(
                    title: "模拟「未购买」拦截状态",
                    systemImage: "lock.shield",
                    subtitle: "用于本地预览未购买用户打开或点击连接时的拦截效果",
                    isOn: Binding(
                        get: { store.licenseManager.simulateUnlicensedInDevMode },
                        set: { enabled in
                            store.setDeveloperSimulateUnlicensed(enabled)
                        }
                    )
                )
            }
        }
    }

    private var badgeIcon: String {
        switch licenseState {
        case .verifiedPaidPurchase: return "checkmark.seal.fill"
        case .developerBuildAuthorized: return "checkmark.shield.fill"
        case .invalidOrTamperedReceipt, .unpurchased: return "lock.shield.fill"
        case .checking: return "shield.lefthalf.filled"
        }
    }

    private var pillLabel: String {
        switch licenseState {
        case .verifiedPaidPurchase: return tr("已授权")
        case .developerBuildAuthorized: return tr("开发测试")
        case .invalidOrTamperedReceipt, .unpurchased: return tr("待解锁")
        case .checking: return tr("校验中")
        }
    }

    private var pillColor: Color {
        switch licenseState {
        case .verifiedPaidPurchase: return .green
        case .developerBuildAuthorized: return SuperRayBrandPalette.themeBlueLight
        case .invalidOrTamperedReceipt: return SuperRayBrandPalette.failureCrimson
        case .unpurchased: return .orange
        case .checking: return .secondary
        }
    }

    private var subtitleText: String {
        switch licenseState {
        case let .verifiedPaidPurchase(envLabel, originalVer, _, _):
            return "\(envLabel) · v\(originalVer)"
        case .developerBuildAuthorized:
            return tr("上架归档后将自动强制要求 AppTransaction 正版签名")
        case .invalidOrTamperedReceipt:
            return tr("购买凭证签名或设备校验失败，连接已锁定")
        case .unpurchased:
            return tr("尚未购买授权，点击刷新凭证或前往商店购买")
        case .checking:
            return tr("正在读取本机购买收据…")
        }
    }
}
