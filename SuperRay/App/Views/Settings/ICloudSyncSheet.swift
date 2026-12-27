import CoreImage.CIFilterBuiltins
import SwiftUI
import UniformTypeIdentifiers

struct ICloudSyncSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var passphraseInput: String = ""
    @State private var revealKey: Bool = false
    @State private var showPairingQR: Bool = false
    @State private var showingQRScanner: Bool = false
    @State private var showingFolderPicker: Bool = false
    @State private var activeChannel: ICloudTransportChannel = .unavailable

    private var trimmedKey: String {
        passphraseInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasValidKey: Bool {
        trimmedKey.count >= 8
    }

    private var fingerprint: String {
        EncryptedICloudSyncService.keyFingerprint(for: trimmedKey)
    }

    var body: some View {
        @Bindable var bindableStore = store

        AdaptiveModalSheet(
            title: tr("端到端加密 iCloud 同步"),
            confirmTitle: tr("完成"),
            isConfirmDisabled: store.isSyncingICloud,
            onConfirm: {
                persistEnteredPassphraseIfNeeded()
                dismiss()
            }
        ) {
            CenteredPageScroll {
                e2eeSecurityArchitectureCard

                transportChannelStatusCard

                masterEncryptionKeyCard

                syncPreferencesCard(syncConfig: $bindableStore.icloudSync)

                manualSyncActionsCard
            }
            .onAppear {
                passphraseInput = EncryptedICloudSyncService.loadSyncPassphraseFromKeychain() ?? ""
                activeChannel = EncryptedICloudSyncService.resolveActiveTransportChannel()
            }
            .sheet(isPresented: $showingQRScanner) {
                QRScannerSheet { scanned in
                    applyScannedKeyPayload(scanned)
                }
            }
            .fileImporter(
                isPresented: $showingFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case let .success(urls) = result, let folder = urls.first {
                    do {
                        try EncryptedICloudSyncService.saveBookmarkedSyncFolder(folder)
                        activeChannel = EncryptedICloudSyncService.resolveActiveTransportChannel()
                        store.showBanner(tr("已关联 iCloud Drive 加密同步目录"), tone: .success)
                    } catch {
                        store.showBanner(error.localizedDescription, tone: .error)
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 560, idealWidth: 630, minHeight: 560, idealHeight: 680)
    }

    // MARK: - 1. Zero-Knowledge E2EE Architecture Banner

    private var e2eeSecurityArchitectureCard: some View {
        SurfaceGroup(contentPadding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)) {
            HStack(alignment: .top, spacing: 12) {
                TonalIconWell(systemImage: "lock.icloud.fill", active: store.icloudSync.isEnabled)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(tr("零知识端到端加密 · AES-256-GCM"))
                            .font(AppTheme.rowTitleMediumFont)
                            .foregroundStyle(.primary)

                        Text("PBKDF2 600K")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                            .foregroundStyle(.secondary)
                    }

                    Text(tr("所有节点、订阅、收藏与分流规则在离开本机前均使用您的专属密钥完成客户端 AES-256-GCM 认证加密，仅向您个人的 Apple iCloud 容器写入密文，任何第三方（包括 Apple 与开发者）均无法解密。"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - 2. Active iCloud Container / Drive Channel Card

    private var transportChannelStatusCard: some View {
        SurfaceGroup(
            title: "iCloud 云端通道状态",
            footer: activeChannel.isReady
                ? "多台登录同一 Apple ID 的 iPhone、iPad 与 Mac 设置相同加密密钥即可自动双向无损合并。"
                : "请在系统设置中登录 iCloud，或点击下方「选择 iCloud Drive 同步文件夹」在 iCloud 云盘内指定任意目录（如 SuperRay）。"
        ) {
            HStack(spacing: 12) {
                Circle()
                    .fill(activeChannel.isReady ? Color.green : Color.orange)
                    .frame(width: 8.5, height: 8.5)

                VStack(alignment: .leading, spacing: 2) {
                    Text(activeChannel.localizedDescription)
                        .font(AppTheme.rowTitleMediumFont)
                        .foregroundStyle(.primary)

                    if let lastDate = store.icloudSync.lastSyncedAt {
                        let dev = store.icloudSync.lastSyncedDeviceName ?? "iCloud"
                        Text(trFormat("最近同步：%@ · 来自 %@", lastDate.formatted(date: .abbreviated, time: .shortened), dev))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } else if let statusMsg = store.icloudSync.lastSyncStatusMessage, !statusMsg.isEmpty {
                        Text(statusMsg)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(activeChannel.isReady ? tr("加密通道已就绪") : tr("需要关联 iCloud Drive 目录"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)

                Button {
                    showingFolderPicker = true
                } label: {
                    Text(activeChannel.isReady ? tr("更换目录") : tr("选择 iCloud 目录"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(SuperRayBrandPalette.themeBlueLight.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 11)
        }
    }

    // MARK: - 3. E2EE Sync Key Management & QR Device Pairing Card

    private var masterEncryptionKeyCard: some View {
        SurfaceGroup(
            title: "端到端同步密钥（仅存于本机钥匙串）",
            trailingHeaderText: hasValidKey ? "\(tr("指纹")) \(fingerprint)" : nil,
            footer: "同步密钥至少 8 位字符，仅安全保存在设备本地 Keychain 中。在其他设备上扫码或粘贴此密钥即可配对解密。"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Group {
                        if revealKey {
                            TextField(tr("输入自定义主密码或点击下方生成随机密钥"), text: $passphraseInput)
                        } else {
                            SecureField(tr("输入自定义主密码或点击下方生成随机密钥"), text: $passphraseInput)
                        }
                    }
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.primary)
                    .disableAutocapitalizationIfSupported()
                    .autocorrectionDisabled()
                    .onSubmit {
                        persistEnteredPassphraseIfNeeded()
                    }

                    Button {
                        revealKey.toggle()
                    } label: {
                        Image(systemName: revealKey ? "eye.slash" : "eye")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.subtleFill(for: colorScheme))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                        }
                )

                HStack(spacing: 8) {
                    Button {
                        let generated = EncryptedICloudSyncService.generateRandomSyncKey()
                        passphraseInput = generated
                        revealKey = true
                        EncryptedICloudSyncService.saveSyncPassphraseToKeychain(generated)
                        HapticsManager.playLightTap()
                        store.showBanner(tr("已生成 256 位高强度端到端同步密钥"), tone: .success)
                    } label: {
                        Label(tr("生成随机密钥"), systemImage: "key.fill")
                            .font(.system(size: 12.5, weight: .medium))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        showingQRScanner = true
                    } label: {
                        Label(tr("扫码配对密钥"), systemImage: "qrcode.viewfinder")
                            .font(.system(size: 12.5, weight: .medium))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 4)

                    if hasValidKey {
                        Button {
                            persistEnteredPassphraseIfNeeded()
                            PlatformClipboard.setString(trimmedKey)
                            store.showBanner(tr("已复制端到端同步密钥"), tone: .success)
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(AppTheme.subtleFill(for: colorScheme)))
                        }
                        .buttonStyle(.plain)

                        Button {
                            persistEnteredPassphraseIfNeeded()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                showPairingQR.toggle()
                            }
                        } label: {
                            Image(systemName: "qrcode")
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(showPairingQR ? Color.white : Color.primary)
                                .frame(width: 30, height: 30)
                                .background(
                                    Circle().fill(
                                        showPairingQR
                                            ? SuperRayBrandPalette.themeBlueLight
                                            : AppTheme.subtleFill(for: colorScheme)
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if showPairingQR && hasValidKey,
                   let qrImage = generatePairingQRCode(for: trimmedKey) {
                    VStack(spacing: 8) {
                        SuperRayQRCodeImageRenderer.originalQRView(cgImage: qrImage, displaySize: 152)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.75)
                                    )
                            )

                        Text(tr("使用另一台 iPhone / iPad / Mac 的「扫码配对密钥」扫描即可一键同步"))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
                }
            }
            .padding(.vertical, 10)
        }
    }

    // MARK: - 4. Sync Switches Card

    private func syncPreferencesCard(syncConfig: Binding<ICloudSyncConfiguration>) -> some View {
        SurfaceGroup(title: "同步策略") {
            SurfaceToggleRow(
                title: "启用多设备端到端加密同步",
                systemImage: "icloud.and.arrow.up.fill",
                subtitle: "唤醒应用或节点变动时自动与 iCloud 加密容器保持一致",
                isOn: Binding(
                    get: { store.icloudSync.isEnabled },
                    set: { newVal in
                        if newVal {
                            guard hasValidKey else {
                                store.showBanner(tr("请先输入至少 8 位同步密钥或点击「生成随机密钥」"), tone: .error)
                                return
                            }
                            persistEnteredPassphraseIfNeeded()
                        }
                        store.icloudSync.isEnabled = newVal
                        store.savePersistedState()
                        if newVal {
                            Task { await store.syncWithICloudNow(announceResult: true) }
                        }
                    }
                )
            )

            SurfaceDivider()

            SurfaceToggleRow(
                title: "配置变动时自动推送加密快照",
                systemImage: "arrow.triangle.2.circlepath.icloud",
                isOn: syncConfig.autoSyncOnChanges
            )
            .onChange(of: store.icloudSync.autoSyncOnChanges) { _, _ in
                store.savePersistedState()
            }

            SurfaceDivider()

            SurfaceToggleRow(
                title: "同步分流地区与自定义 IP 规则",
                systemImage: "globe.americas",
                isOn: syncConfig.syncRoutingRules
            )
            .onChange(of: store.icloudSync.syncRoutingRules) { _, _ in
                store.savePersistedState()
            }
        }
    }

    // MARK: - 5. Manual Push / Merge Actions Card

    private var manualSyncActionsCard: some View {
        SurfaceGroup(contentPadding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)) {
            if store.isSyncingICloud {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(tr("正在执行端到端加密与多端无冲突合并…"))
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 10) {
                    Button {
                        guard hasValidKey else {
                            store.showBanner(tr("请先设置至少 8 位同步密钥"), tone: .error)
                            return
                        }
                        persistEnteredPassphraseIfNeeded()
                        Task {
                            await store.syncWithICloudNow(announceResult: true)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.triangle.2.circlepath.icloud.fill")
                                .font(.system(size: 14.5, weight: .semibold))
                            Text(tr("立即双向加密合并同步"))
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(hasValidKey && activeChannel.isReady ? Color.white : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(
                                    hasValidKey && activeChannel.isReady
                                        ? SuperRayBrandPalette.themeBlueLight
                                        : AppTheme.subtleFill(for: colorScheme)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasValidKey || !activeChannel.isReady)

                    Button {
                        guard hasValidKey else { return }
                        persistEnteredPassphraseIfNeeded()
                        Task {
                            await store.pushLocalToICloudOnly()
                        }
                    } label: {
                        Text(tr("仅将本机配置加密上传至 iCloud"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasValidKey || !activeChannel.isReady)
                }
            }
        }
    }

    // MARK: - Helpers

    private func persistEnteredPassphraseIfNeeded() {
        if hasValidKey {
            EncryptedICloudSyncService.saveSyncPassphraseToKeychain(trimmedKey)
        }
    }

    private func applyScannedKeyPayload(_ raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: clean),
           url.scheme?.lowercased() == SuperRayConstants.urlScheme,
           let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let keyParam = comps.queryItems?.first(where: { $0.name == "k" })?.value,
           !keyParam.isEmpty {
            passphraseInput = keyParam
        } else {
            passphraseInput = clean
        }
        if hasValidKey {
            EncryptedICloudSyncService.saveSyncPassphraseToKeychain(trimmedKey)
            store.showBanner(trFormat("已配对同步密钥（指纹 %@）", fingerprint), tone: .success)
        }
    }

    private func generatePairingQRCode(for secret: String) -> CGImage? {
        var comps = URLComponents()
        comps.scheme = SuperRayConstants.urlScheme
        comps.host = "icloud-key"
        comps.queryItems = [URLQueryItem(name: "k", value: secret)]
        let qrPayload = comps.string ?? secret
        return SuperRayQRCodeImageRenderer.makeCrispQRCGImage(from: qrPayload, targetPixelSize: 520)
    }
}
