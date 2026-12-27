import SwiftUI

struct SubscriptionSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var existingSource: SubscriptionSource? = nil

    @State private var name = ""
    @State private var url = ""
    @State private var userAgent = "SuperRay/1.0"
    @State private var ageSecretKey = ""
    @State private var autoUpdateEnabled = true
    @State private var updateIntervalHours = 24
    @State private var showAdvanced = false
    @State private var isSubmitting = false

    var body: some View {
        AdaptiveModalSheet(
            title: existingSource == nil ? tr("添加订阅") : tr("编辑订阅"),
            cancelTitle: tr("取消"),
            onCancel: { dismiss() },
            confirmTitle: existingSource == nil ? tr("拉取并保存") : tr("保存"),
            isConfirmDisabled: url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            isConfirmLoading: isSubmitting,
            onConfirm: {
                Task { await submit() }
            }
        ) {
            CenteredPageScroll {
                SurfaceGroup(
                    title: "订阅源信息",
                    footer: "支持 VLESS、VMess、Trojan、Shadowsocks、Hysteria2、TUIC、AnyTLS 标准订阅链接及 JSON 配置。"
                ) {
                    SurfaceInputRow(title: "名称", placeholder: "如：主力专线（选填）", text: $name)
                    SurfaceDivider(leadingInset: 0)
                    SurfaceInputRow(
                        title: "订阅 URL",
                        placeholder: "https://example.com/sub...",
                        text: $url,
                        monospaced: true,
                        keyboard: .url
                    )
                }

                SurfaceGroup(title: "自动同步策略") {
                    SurfaceToggleRow(
                        title: "自动后台更新",
                        systemImage: "clock.arrow.2.circlepath",
                        isOn: $autoUpdateEnabled
                    )

                    if autoUpdateEnabled {
                        SurfaceDivider()
                        HStack {
                            AppleRowLabel(title: "更新周期", systemImage: "calendar.badge.clock")
                            Spacer()
                            Picker(tr("更新周期"), selection: $updateIntervalHours) {
                                Text(tr("每 6 小时")).tag(6)
                                Text(tr("每 12 小时")).tag(12)
                                Text(tr("每 24 小时")).tag(24)
                                Text(tr("每 72 小时")).tag(72)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        .padding(.vertical, 9)
                    }
                }

                SurfaceGroup(
                    title: "高级安全与请求头",
                    footer: "若订阅内容采用 Age 公钥加密防护，填入对应私钥即可在内存安全解密。"
                ) {
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            showAdvanced.toggle()
                        }
                    } label: {
                        HStack {
                            AppleRowLabel(title: "User-Agent 与 Age 私钥", systemImage: "key.horizontal")
                            Spacer()
                            Image(systemName: showAdvanced ? "chevron.up" : "chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showAdvanced {
                        SurfaceDivider(leadingInset: 0)
                        SurfaceInputRow(
                            title: "User-Agent",
                            placeholder: "SuperRay/1.0",
                            text: $userAgent,
                            monospaced: true
                        )
                        SurfaceDivider(leadingInset: 0)
                        HStack(spacing: 12) {
                            Text(tr("Age 私钥"))
                                .font(AppTheme.rowTitleFont)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .layoutPriority(1)
                            Spacer(minLength: 12)
                            #if os(macOS)
                            SecureField("AGE-SECRET-KEY-1...", text: $ageSecretKey)
                                .textFieldStyle(.plain)
                                .font(AppTheme.secondaryValueFont.monospaced())
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(minWidth: 190, maxWidth: 320)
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
                            SecureField("AGE-SECRET-KEY-1...", text: $ageSecretKey)
                                .font(AppTheme.secondaryValueFont.monospaced())
                                .multilineTextAlignment(.trailing)
                                .disableAutocapitalizationIfSupported()
                                .autocorrectionDisabled()
                            #endif
                        }
                        .padding(.vertical, 10)
                    }
                }
            }
            .onAppear {
                if let existingSource {
                    name = existingSource.name
                    url = existingSource.url
                    userAgent = existingSource.userAgent
                    ageSecretKey = existingSource.ageSecretKey
                    autoUpdateEnabled = existingSource.autoUpdateEnabled
                    updateIntervalHours = existingSource.updateIntervalHours
                    showAdvanced = !existingSource.ageSecretKey.isEmpty
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 520, idealWidth: 580, minHeight: 490, idealHeight: 580)
    }

    private func submit() async {
        isSubmitting = true
        defer { isSubmitting = false }
        let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (URL(string: cleanURL)?.host ?? tr("订阅源"))
            : name.trimmingCharacters(in: .whitespacesAndNewlines)

        let source = SubscriptionSource(
            id: existingSource?.id ?? UUID(),
            name: resolvedName,
            url: cleanURL,
            userAgent: userAgent,
            ageSecretKey: ageSecretKey,
            autoUpdateEnabled: autoUpdateEnabled,
            updateIntervalHours: updateIntervalHours,
            lastUpdatedAt: existingSource?.lastUpdatedAt
        )
        await store.addOrUpdateSubscription(source, refreshNow: true)
        dismiss()
    }
}
