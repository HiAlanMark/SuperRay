import SwiftUI

struct RegionConfirmBeforeConnectSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var onConfirmAndConnect: () -> Void

    @State private var showingFullPicker = false

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView(.vertical, showsIndicators: false) {
                    regionConfirmContentStack
                        .padding(.horizontal, 22)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
            }
            .background(PureCanvasBackground())
            .inlineNavigationBarIfSupported()
            #if !os(macOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("取消")) {
                        dismiss()
                    }
                }
            }
            #endif
            .task {
                await store.refreshDetectedPublicIP()
            }
            .sheet(isPresented: $showingFullPicker) {
                RegionMultiPickerSheet(
                    initialCodes: store.routing.normalizedRegions,
                    policy: store.routing.regionPolicy
                ) { codes in
                    let normalized = GeoIPRegionCatalog.normalizeCodes(codes)
                    store.routing.selectedRegionCodes = normalized
                    store.savePersistedState()
                    if !normalized.isEmpty {
                        dismiss()
                        onConfirmAndConnect()
                    }
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 440, idealWidth: 480, minHeight: 370, idealHeight: 400)
        .presentationDetents([.height(390), .large])
    }

    private var regionConfirmContentStack: some View {
        VStack(spacing: 22) {
                Spacer(minLength: 8)

                if let info = store.detectedPublicIP,
                   let region = GeoIPRegionCatalog.item(for: info.countryCode) {
                    VStack(spacing: 14) {
                        RegionFlagBadge(code: region.code, width: 54, height: 36, cornerRadius: 8)
                            .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 3)

                        VStack(spacing: 6) {
                            Text(tr("确认分流国家与地区"))
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.primary)

                            Text(trFormat("检测到当前网络位于「%@」(%@)，是否按该国家/地区进行 IP 分流？", region.localizedName, info.ip))
                                .font(AppTheme.secondaryValueFont)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 12)
                        }

                        Text(store.routing.regionPolicy.detail)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(AppTheme.subtleFill(for: colorScheme)))
                    }

                    VStack(spacing: 10) {
                        Button {
                            store.routing.selectedRegionCodes = [region.code]
                            store.savePersistedState()
                            dismiss()
                            onConfirmAndConnect()
                        } label: {
                            Text(trFormat("确认使用「%@」并连接", region.localizedName))
                                .font(.system(size: 15.5, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color.primary)
                                )
                                .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        }
                        .buttonStyle(.plain)

                        Button {
                            showingFullPicker = true
                        } label: {
                            Text(tr("更改或多选其他国家与地区…"))
                                .font(.system(size: 15, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                                        }
                                )
                                .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(AppTheme.subtleFill(for: colorScheme))
                                .frame(width: 60, height: 60)
                            if store.isDetectingPublicIP {
                                ProgressView()
                            } else {
                                Image(systemName: "globe")
                                    .font(.system(size: 24, weight: .medium))
                                    .foregroundStyle(.primary)
                            }
                        }

                        VStack(spacing: 6) {
                            Text(store.isDetectingPublicIP ? tr("正在识别当前网络所在地…") : tr("尚未选择分流国家与地区"))
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(.primary)

                            Text(tr("您可以选择一个或多个需要按 IP 分流的国家与地区，或直接改为全局代理连接。"))
                                .font(AppTheme.secondaryValueFont)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 12)
                        }
                    }

                    VStack(spacing: 10) {
                        Button {
                            showingFullPicker = true
                        } label: {
                            Text(tr("选择分流国家与地区…"))
                                .font(.system(size: 15.5, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color.primary)
                                )
                                .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        }
                        .buttonStyle(.plain)
                    }
                }

                #if os(macOS)
                HStack(spacing: 12) {
                    Button {
                        dismiss()
                    } label: {
                        Text(tr("取消"))
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 18)
                            .frame(height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(AppTheme.elevatedCardFill(for: colorScheme))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                                    }
                            )
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)

                    Button {
                        store.routing.mode = .globalProxy
                        store.savePersistedState()
                        dismiss()
                        onConfirmAndConnect()
                    } label: {
                        Text(tr("不按地区分流，改用全局代理连接"))
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                #else
                Button {
                    store.routing.mode = .globalProxy
                    store.savePersistedState()
                    dismiss()
                    onConfirmAndConnect()
                } label: {
                    Text(tr("不按地区分流，改用全局代理连接"))
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                #endif

                Spacer(minLength: 4)
        }
    }
}
