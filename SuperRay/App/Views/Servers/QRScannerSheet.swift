import CoreImage
import CoreImage.CIFilterBuiltins
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import Vision

#if os(iOS)
import AVFoundation
import UIKit
#elseif os(macOS)
import AppKit
import CoreGraphics
import ScreenCaptureKit
#endif

// MARK: - High-Accuracy Dual Vision + CoreImage + Inverted-Color QR Decoder

enum QRImageDecoder {
    /// Decodes all unique QR code payloads from a `CGImage` using:
    /// 1) Apple Vision `VNDetectBarcodesRequest` (`.qr`) — handles small QR codes on large 4K/5K displays and angled shots
    /// 2) CoreImage `CIDetector` high-accuracy pass
    /// 3) Color-inverted pass (`CIColorInvert`) — catches white-on-black dark-mode & SSH Terminal ANSI QR codes
    static func decodeQRCodes(from cgImage: CGImage) -> [String] {
        var ordered: [String] = []
        var seen = Set<String>()

        func record(_ raw: String?) {
            guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !trimmed.isEmpty,
                  seen.insert(trimmed).inserted else {
                return
            }
            ordered.append(trimmed)
        }

        // Pass 1: Apple Vision Barcode Detector (best for small QR codes inside full-screen desktop captures)
        let visionReq = VNDetectBarcodesRequest()
        visionReq.symbologies = [.qr]
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        if (try? handler.perform([visionReq])) != nil,
           let observations = visionReq.results {
            for obs in observations {
                record(obs.payloadStringValue)
            }
        }

        // Pass 2: CoreImage High-Accuracy Detector
        let ciImage = CIImage(cgImage: cgImage)
        let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: nil,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        )
        if let features = detector?.features(in: ciImage) as? [CIQRCodeFeature] {
            for feat in features {
                record(feat.messageString)
            }
        }

        // Pass 3: Inverted-color fallback for white-on-black Terminal / Dark Mode QR codes
        if ordered.isEmpty {
            let invert = CIFilter.colorInvert()
            invert.inputImage = ciImage
            if let invertedCI = invert.outputImage {
                if let features = detector?.features(in: invertedCI) as? [CIQRCodeFeature] {
                    for feat in features {
                        record(feat.messageString)
                    }
                }
                if ordered.isEmpty {
                    let ciCtx = CIContext()
                    if let invertedCG = ciCtx.createCGImage(invertedCI, from: invertedCI.extent) {
                        let invReq = VNDetectBarcodesRequest()
                        invReq.symbologies = [.qr]
                        let invHandler = VNImageRequestHandler(cgImage: invertedCG, options: [:])
                        if (try? invHandler.perform([invReq])) != nil,
                           let obsList = invReq.results {
                            for obs in obsList {
                                record(obs.payloadStringValue)
                            }
                        }
                    }
                }
            }
        }

        return ordered
    }

    static func decodeQRCodes(from data: Data) -> [String] {
        guard let ciImage = CIImage(data: data) else { return [] }
        let context = CIContext()
        if let cg = context.createCGImage(ciImage, from: ciImage.extent) {
            return decodeQRCodes(from: cg)
        }
        let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: nil,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        )
        let features = detector?.features(in: ciImage) as? [CIQRCodeFeature] ?? []
        return features.compactMap(\.messageString).filter { !$0.isEmpty }
    }

    /// Ranks and filters detected screen QR codes so valid SuperRay / Xray proxy share links & subscription URLs come first.
    static func prioritizeProxyPayloads(_ payloads: [String]) -> [String] {
        guard payloads.count > 1 else { return payloads }
        let proxyPrefixes = [
            "vless://", "vmess://", "trojan://", "ss://", "shadowtls://",
            "hysteria2://", "hy2://", "hysteria://", "tuic://", "anytls://",
            "ssh://", "masque://", "wireguard://", "wg://", "ikev2://",
            "socks://", "socks5://", "superray://", "https://", "http://",
        ]
        let proxyMatches = payloads.filter { item in
            let lower = item.lowercased()
            return proxyPrefixes.contains(where: { lower.hasPrefix($0) }) || lower.hasPrefix("{")
        }
        return proxyMatches.isEmpty ? payloads : proxyMatches
    }
}

// MARK: - macOS Full-Screen Multi-Display QR Code Scanner (`ScreenCaptureKit`)

#if os(macOS)
enum MacScreenQRScanOutcome: Equatable {
    case found([String])
    case permissionRequired
    case noQRCodeOnScreen
}

@MainActor
enum MacScreenQRScanner {
    static var hasScreenCapturePermission: Bool {
        CGPreflightScreenCaptureAccess()
    }

    @discardableResult
    static func requestScreenCapturePermission() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    static func openSystemScreenCaptureSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Scans all connected macOS displays for visible QR codes while automatically excluding SuperRay's own windows
    /// so QR codes in Safari / Chrome / Telegram behind SuperRay are still recognized immediately.
    static func scanAllScreens() async -> MacScreenQRScanOutcome {
        guard CGPreflightScreenCaptureAccess() else {
            _ = CGRequestScreenCaptureAccess()
            return .permissionRequired
        }

        let currentPID = ProcessInfo.processInfo.processIdentifier
        var collected: [String] = []
        var seen = Set<String>()

        func appendPayloads(_ items: [String]) {
            for item in items where seen.insert(item).inserted {
                collected.append(item)
            }
        }

        // Primary Engine: ScreenCaptureKit excluding SuperRay's own app windows at full Retina scale
        if let shareable = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) {
            let selfApps = shareable.applications.filter { $0.processID == currentPID }

            for display in shareable.displays {
                let matchingScreen = NSScreen.screens.first { screen in
                    (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == display.displayID
                }
                let backingScale = matchingScreen?.backingScaleFactor ?? 2.0

                let filter = SCContentFilter(
                    display: display,
                    excludingApplications: selfApps,
                    exceptingWindows: []
                )
                let config = SCStreamConfiguration()
                config.width = max(display.width, Int(CGFloat(display.width) * backingScale))
                config.height = max(display.height, Int(CGFloat(display.height) * backingScale))
                config.showsCursor = false

                if let cgImage = try? await SCScreenshotManager.captureImage(
                    contentFilter: filter,
                    configuration: config
                ) {
                    let decoded = await Task.detached(priority: .userInitiated) {
                        QRImageDecoder.decodeQRCodes(from: cgImage)
                    }.value
                    appendPayloads(decoded)
                }
            }

            // Secondary high-detail window pass if a tiny QR code sits inside an individual window
            if collected.isEmpty {
                let candidateWindows = shareable.windows.filter { win in
                    guard win.isOnScreen,
                          win.frame.width >= 120,
                          win.frame.height >= 120,
                          win.owningApplication?.processID != currentPID,
                          win.windowLayer == 0 else {
                        return false
                    }
                    return true
                }

                for win in candidateWindows.prefix(10) {
                    let winFilter = SCContentFilter(desktopIndependentWindow: win)
                    let cfg = SCStreamConfiguration()
                    cfg.width = max(Int(win.frame.width * 2), 400)
                    cfg.height = max(Int(win.frame.height * 2), 400)
                    cfg.showsCursor = false
                    if let cgImage = try? await SCScreenshotManager.captureImage(
                        contentFilter: winFilter,
                        configuration: cfg
                    ) {
                        let decoded = await Task.detached(priority: .userInitiated) {
                            QRImageDecoder.decodeQRCodes(from: cgImage)
                        }.value
                        appendPayloads(decoded)
                        if !collected.isEmpty { break }
                    }
                }
            }
            // Third pass: Full display capture including all windows in case a QR code is inside a floating overlay
            if collected.isEmpty {
                for display in shareable.displays {
                    let fullFilter = SCContentFilter(display: display, excludingWindows: [])
                    let cfg = SCStreamConfiguration()
                    cfg.width = display.width * 2
                    cfg.height = display.height * 2
                    cfg.showsCursor = false
                    if let cgImage = try? await SCScreenshotManager.captureImage(
                        contentFilter: fullFilter,
                        configuration: cfg
                    ) {
                        let decoded = await Task.detached(priority: .userInitiated) {
                            QRImageDecoder.decodeQRCodes(from: cgImage)
                        }.value
                        appendPayloads(decoded)
                    }
                }
            }
        }

        let prioritized = QRImageDecoder.prioritizeProxyPayloads(collected)
        if prioritized.isEmpty {
            return .noQRCodeOnScreen
        }
        return .found(prioritized)
    }

    /// Reads an image directly from the macOS clipboard (`Cmd+Ctrl+Shift+4` screenshot) and decodes QR codes.
    static func decodeClipboardImage() -> [String] {
        guard let nsImage = NSImage(pasteboard: NSPasteboard.general) else { return [] }
        var rect = CGRect(origin: .zero, size: nsImage.size)
        if let cgImage = nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil) {
            return QRImageDecoder.prioritizeProxyPayloads(QRImageDecoder.decodeQRCodes(from: cgImage))
        }
        if let tiff = nsImage.tiffRepresentation {
            return QRImageDecoder.prioritizeProxyPayloads(QRImageDecoder.decodeQRCodes(from: tiff))
        }
        return []
    }
}
#endif

// MARK: - Unified Cross-Platform QR Scanner View (Live Camera on iOS/iPadOS; Screen Scanner Assistant on macOS)

struct QRScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var autoScanMacScreenOnAppear: Bool = true
    var initialMacOutcome: MacScreenQRScanOutcomeState? = nil
    var onDetectCode: (String) -> Void

    enum MacScreenQRScanOutcomeState: Equatable {
        case scanning
        case permissionRequired
        case noQRCodeFound
    }

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showingFileImporter = false
    @State private var errorText: String?

    #if os(iOS)
    private enum IOSCameraState: Equatable {
        case checkingPermission
        case liveCamera
        case permissionDenied
        case simulatorNoCamera
    }

    @State private var cameraState: IOSCameraState = .checkingPermission
    @State private var isTorchOn: Bool = false
    @State private var hasTorchHardware: Bool = false
    @State private var scanLineOffset: CGFloat = -102
    #elseif os(macOS)
    @State private var macState: MacScreenQRScanOutcomeState = .scanning
    @State private var isRescanningScreen: Bool = false
    #endif

    var body: some View {
        Group {
            #if os(iOS)
            iosCameraTheatreView
            #elseif os(macOS)
            macScreenScannerSheetView
            #endif
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await decodeQRFromPhoto(newItem)
            }
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let first = urls.first else { return }
                let secured = first.startAccessingSecurityScopedResource()
                defer {
                    if secured { first.stopAccessingSecurityScopedResource() }
                }
                if let data = try? Data(contentsOf: first) {
                    decodeQRFromImageData(data)
                } else {
                    errorText = tr("无法读取所选图片。")
                }
            case .failure:
                break
            }
        }
    }

    // MARK: - iPhone & iPad Full-Stage Live Camera Viewfinder

    #if os(iOS)
    private var iosCameraTheatreView: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch cameraState {
            case .checkingPermission:
                VStack(spacing: 14) {
                    ProgressView()
                        .tint(.white)
                        .controlSize(.large)
                    Text(tr("正在启动摄像头…"))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                }

            case .liveCamera:
                LiveCameraQRPreview(
                    isTorchOn: $isTorchOn,
                    onTorchAvailability: { available in
                        hasTorchHardware = available
                    },
                    onFoundCode: { payload in
                        HapticsManager.playLightTap()
                        onDetectCode(payload)
                        dismiss()
                    }
                )
                .ignoresSafeArea()

                cameraReticleMaskAndOverlay

            case .permissionDenied:
                iosCameraPermissionDeniedView

            case .simulatorNoCamera:
                iosSimulatorFallbackView
            }

            // Floating Top Bar: Torch (Left) | Title (Center) | Close `xmark` (Right)
            VStack {
                HStack(spacing: 12) {
                    if cameraState == .liveCamera && hasTorchHardware {
                        Button {
                            HapticsManager.playLightTap()
                            isTorchOn.toggle()
                        } label: {
                            Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                .font(.system(size: 15.5, weight: .semibold))
                                .foregroundStyle(isTorchOn ? Color.yellow : Color.white)
                                .frame(width: 38, height: 38)
                                .background(
                                    Circle()
                                        .fill(isTorchOn ? Color.white.opacity(0.24) : Color.black.opacity(0.45))
                                        .overlay {
                                            Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8)
                                        }
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("手电筒"))
                    } else {
                        Color.clear.frame(width: 38, height: 38)
                    }

                    Spacer()

                    Text(tr("扫描二维码"))
                        .font(.system(size: 16.5, weight: .semibold))
                        .foregroundStyle(.white)

                    Spacer()

                    Button {
                        isTorchOn = false
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(
                                Circle()
                                    .fill(Color.black.opacity(0.45))
                                    .overlay {
                                        Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8)
                                    }
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("关闭"))
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)

                Spacer()

                // Discreet Bottom Secondary Action Strip (Album / Local Image fallback without blocking camera!)
                VStack(spacing: 10) {
                    if let errorText {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text(errorText)
                        }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.red.opacity(0.85))
                        )
                    }

                    HStack(spacing: 12) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            HStack(spacing: 6) {
                                Image(systemName: "photo.on.rectangle")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(tr("相册选图"))
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.black.opacity(0.52))
                                    .overlay {
                                        Capsule(style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8)
                                    }
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            showingFileImporter = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "folder")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(tr("文件导入"))
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.black.opacity(0.52))
                                    .overlay {
                                        Capsule(style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8)
                                    }
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 28)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            await prepareIOSCameraAccess()
        }
    }

    private var cameraReticleMaskAndOverlay: some View {
        GeometryReader { geo in
            let boxSize = min(256.0, min(geo.size.width, geo.size.height) * 0.66)
            let boxRect = CGRect(
                x: (geo.size.width - boxSize) / 2,
                y: (geo.size.height - boxSize) / 2 - 14,
                width: boxSize,
                height: boxSize
            )

            ZStack {
                // Dimmed outer theatre vignette with crystal-clear center cutout
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: geo.size))
                    path.addRoundedRect(
                        in: boxRect,
                        cornerSize: CGSize(width: 26, height: 26),
                        style: .continuous
                    )
                }
                .fill(Color.black.opacity(0.46), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                // Viewfinder Glass Rim + Glowing Theme-Blue Corner Brackets + Animated Sweep Line
                ZStack {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)

                    QRViewfinderCornersShape(cornerRadius: 26, armLength: 28)
                        .stroke(
                            SuperRayBrandPalette.themeBlueLight,
                            style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                        )
                        .shadow(color: SuperRayBrandPalette.themeBlueLight.opacity(0.55), radius: 8)

                    // Smooth sweeping laser glow bar
                    LinearGradient(
                        colors: [
                            SuperRayBrandPalette.themeBlueLight.opacity(0.0),
                            SuperRayBrandPalette.themeBlueLight.opacity(0.88),
                            Color.cyan.opacity(0.95),
                            SuperRayBrandPalette.themeBlueLight.opacity(0.88),
                            SuperRayBrandPalette.themeBlueLight.opacity(0.0),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: boxSize - 28, height: 2.5)
                    .shadow(color: Color.cyan.opacity(0.65), radius: 6)
                    .offset(y: scanLineOffset)
                }
                .frame(width: boxSize, height: boxSize)
                .position(x: boxRect.midX, y: boxRect.midY)
                .allowsHitTesting(false)
                .onAppear {
                    let halfTravel = max(60, boxSize * 0.40)
                    scanLineOffset = -halfTravel
                    withAnimation(.easeInOut(duration: 2.1).repeatForever(autoreverses: true)) {
                        scanLineOffset = halfTravel
                    }
                }

                Text(tr("将节点或订阅二维码放入框内即可自动识别"))
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.black.opacity(0.46))
                    )
                    .position(x: boxRect.midX, y: boxRect.maxY + 30)
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
    }

    private var iosCameraPermissionDeniedView: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 76, height: 76)
                Image(systemName: "camera.fill")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(.white)
            }

            Text(tr("需要开启相机权限"))
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.white)

            Text(tr("请在系统设置中允许 SuperRay 访问摄像头，即可直接对准二维码实时扫码导入。"))
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Label(tr("前往系统设置开启相机"), systemImage: "gearshape.fill")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background(
                        Capsule(style: .continuous)
                            .fill(SuperRayBrandPalette.themeBlueLight)
                    )
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(.horizontal, 28)
    }

    private var iosSimulatorFallbackView: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 72, height: 72)
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.white)
            }

            Text(tr("当前设备无可用物理摄像头"))
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)

            Text(tr("在 iPhone 或 iPad 真机上点开将直接启动后置摄像头扫码；当前环境可使用下方「相册选图」或「文件导入」。"))
                .font(.system(size: 13.5))
                .foregroundStyle(.white.opacity(0.72))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 310)
        }
        .padding(.horizontal, 28)
    }

    @MainActor
    private func prepareIOSCameraAccess() async {
        guard LiveCameraQRPreview.discoverBestCamera() != nil else {
            cameraState = .simulatorNoCamera
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraState = .liveCamera
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            cameraState = granted ? .liveCamera : .permissionDenied
        case .denied, .restricted:
            cameraState = .permissionDenied
        @unknown default:
            cameraState = .permissionDenied
        }
    }
    #endif

    // MARK: - macOS Screen QR Scanner Assistant Sheet

    #if os(macOS)
    private var macScreenScannerSheetView: some View {
        AdaptiveModalSheet(
            title: tr("扫描屏幕二维码"),
            cancelTitle: tr("关闭"),
            onCancel: { dismiss() }
        ) {
            CenteredPageScroll {
                SurfaceGroup(
                    contentPadding: EdgeInsets(top: 24, leading: 22, bottom: 24, trailing: 22)
                ) {
                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(SuperRayBrandPalette.themeBlueLight.opacity(colorScheme == .dark ? 0.18 : 0.10))
                                .frame(width: 68, height: 68)

                            if macState == .scanning || isRescanningScreen {
                                ProgressView()
                                    .controlSize(.regular)
                            } else {
                                Image(systemName: macState == .permissionRequired ? "lock.display" : "macwindow.and.cursorarrow")
                                    .font(.system(size: 26, weight: .medium))
                                    .foregroundStyle(SuperRayBrandPalette.themeBlueLight)
                            }
                        }

                        if macState == .permissionRequired {
                            Text(tr("需要开启「录屏与系统录音」权限以识别屏幕二维码"))
                                .font(.system(size: 16.5, weight: .semibold))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.center)

                            Text(tr("Mac 端无需使用摄像头，SuperRay 会直接自动扫描您电脑屏幕上任意网页或窗口中的二维码。请在系统设置中勾选允许 SuperRay，然后点击重新扫描。"))
                                .font(AppTheme.secondaryValueFont)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 420)

                            HStack(spacing: 10) {
                                Button {
                                    MacScreenQRScanner.openSystemScreenCaptureSettings()
                                } label: {
                                    Label(tr("打开系统权限设置"), systemImage: "gearshape.fill")
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 16)
                                        .frame(height: 36)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(SuperRayBrandPalette.themeBlueLight)
                                        )
                                }
                                .buttonStyle(.plain)

                                Button {
                                    Task { await performMacScreenScan() }
                                } label: {
                                    Label(tr("已授权，重新扫描屏幕"), systemImage: "viewfinder")
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .padding(.horizontal, 15)
                                        .frame(height: 36)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(AppTheme.subtleFill(for: colorScheme))
                                                .overlay {
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.85)
                                                }
                                        )
                                }
                                .buttonStyle(.plain)
                                .disabled(isRescanningScreen)
                            }
                            .padding(.top, 4)
                        } else if macState == .scanning {
                            Text(tr("正在自动扫描屏幕上的二维码…"))
                                .font(.system(size: 16.5, weight: .semibold))
                                .foregroundStyle(.primary)

                            Text(tr("正在检索所有显示器窗口中的节点与订阅二维码"))
                                .font(AppTheme.secondaryValueFont)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(tr("未在当前屏幕画面中发现二维码"))
                                .font(.system(size: 16.5, weight: .semibold))
                                .foregroundStyle(.primary)

                            Text(tr("请将包含二维码的浏览器、聊天窗口或图片展示在电脑屏幕上（无需移开本窗口），然后点击下方「重新扫描当前屏幕」。"))
                                .font(AppTheme.secondaryValueFont)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 420)

                            Button {
                                Task { await performMacScreenScan() }
                            } label: {
                                Label(
                                    isRescanningScreen ? tr("正在扫描屏幕…") : tr("重新扫描当前屏幕"),
                                    systemImage: "qrcode.viewfinder"
                                )
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .frame(height: 36)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(SuperRayBrandPalette.themeBlueLight)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(isRescanningScreen)
                            .padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                // Convenient Secondary Fallbacks on macOS (Clipboard Screenshot / Local File / Drag & Drop)
                SurfaceGroup(title: "其他辅助识别方式") {
                    HStack(spacing: 10) {
                        Button {
                            let payloads = MacScreenQRScanner.decodeClipboardImage()
                            if payloads.isEmpty {
                                errorText = tr("剪贴板中未检测到包含有效二维码的截图。")
                            } else {
                                errorText = nil
                                onDetectCode(payloads.joined(separator: "\n"))
                                dismiss()
                            }
                        } label: {
                            Label(tr("识别剪贴板截图"), systemImage: "doc.on.clipboard")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                                        }
                                )
                        }
                        .buttonStyle(.plain)

                        Button {
                            showingFileImporter = true
                        } label: {
                            Label(tr("选择本地图片文件"), systemImage: "folder")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(AppTheme.subtleFill(for: colorScheme))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .strokeBorder(AppTheme.hairlineColor(for: colorScheme), lineWidth: 0.8)
                                        }
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 6)
                }

                if let errorText {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.circle.fill")
                        Text(errorText)
                    }
                    .font(AppTheme.metaFont)
                    .foregroundStyle(Color.red)
                    .frame(maxWidth: .infinity)
                }
            }
            .onAppear {
                if let preset = initialMacOutcome {
                    macState = preset
                } else if autoScanMacScreenOnAppear {
                    Task { await performMacScreenScan() }
                } else {
                    macState = MacScreenQRScanner.hasScreenCapturePermission ? .noQRCodeFound : .permissionRequired
                }
            }
        }
        .adaptiveSheetFrame(minWidth: 500, idealWidth: 540, minHeight: 390, idealHeight: 440)
    }

    @MainActor
    private func performMacScreenScan() async {
        errorText = nil
        isRescanningScreen = true
        defer { isRescanningScreen = false }

        let outcome = await MacScreenQRScanner.scanAllScreens()
        switch outcome {
        case let .found(payloads):
            HapticsManager.playLightTap()
            onDetectCode(payloads.joined(separator: "\n"))
            dismiss()
        case .permissionRequired:
            macState = .permissionRequired
        case .noQRCodeOnScreen:
            macState = .noQRCodeFound
        }
    }
    #endif

    // MARK: - Shared Photo / Image Data QR Decoding

    private func decodeQRFromPhoto(_ item: PhotosPickerItem) async {
        errorText = nil
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            errorText = tr("无法读取所选图片。")
            return
        }
        decodeQRFromImageData(data)
    }

    private func decodeQRFromImageData(_ data: Data) {
        errorText = nil
        let messages = QRImageDecoder.prioritizeProxyPayloads(QRImageDecoder.decodeQRCodes(from: data))
        if messages.isEmpty {
            errorText = tr("未在图片中识别到有效二维码。")
        } else {
            HapticsManager.playLightTap()
            onDetectCode(messages.joined(separator: "\n"))
            dismiss()
        }
    }
}

// MARK: - Viewfinder Corner Brackets Vector Shape & Native iOS `AVCaptureSession` Controller

#if os(iOS)
private struct QRViewfinderCornersShape: Shape {
    var cornerRadius: CGFloat = 26
    var armLength: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = min(cornerRadius, min(rect.width, rect.height) * 0.25)
        let arm = min(armLength, min(rect.width, rect.height) * 0.35)

        // Top-Left
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.minY + r),
            radius: r,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        p.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))

        // Top-Right
        p.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.minY + r),
            radius: r,
            startAngle: .degrees(270),
            endAngle: .degrees(0),
            clockwise: false
        )
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))

        // Bottom-Right
        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        p.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))

        // Bottom-Left
        p.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))

        return p
    }
}

private struct LiveCameraQRPreview: UIViewControllerRepresentable {
    @Binding var isTorchOn: Bool
    var onTorchAvailability: (Bool) -> Void
    var onFoundCode: (String) -> Void

    static func discoverBestCamera() -> AVCaptureDevice? {
        if let back = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) {
            return back
        }
        if let fallbackDefault = AVCaptureDevice.default(for: .video) {
            return fallbackDefault
        }
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInWideAngleCamera,
                .builtInTripleCamera,
                .builtInDualWideCamera,
                .builtInDualCamera,
                .builtInUltraWideCamera,
                .external,
            ],
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices.first
    }

    func makeUIViewController(context: Context) -> LiveScannerViewController {
        let controller = LiveScannerViewController()
        controller.onFoundCode = onFoundCode
        controller.onTorchAvailability = onTorchAvailability
        return controller
    }

    func updateUIViewController(_ uiViewController: LiveScannerViewController, context: Context) {
        uiViewController.setTorch(enabled: isTorchOn)
    }

    final class LiveScannerViewController: UIViewController,
        AVCaptureMetadataOutputObjectsDelegate,
        AVCaptureVideoDataOutputSampleBufferDelegate,
        @unchecked Sendable
    {
        var onFoundCode: ((String) -> Void)?
        var onTorchAvailability: ((Bool) -> Void)?

        private let session = AVCaptureSession()
        private let sessionQueue = DispatchQueue(label: "com.superray.app.camera.qr", qos: .userInitiated)
        private let visionQueue = DispatchQueue(label: "com.superray.app.camera.vision", qos: .userInitiated)
        private let stateLock = NSLock()

        private var activeDevice: AVCaptureDevice?
        private var previewLayer: AVCaptureVideoPreviewLayer?
        private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
        private var rotationObservation: NSKeyValueObservation?
        private var didEmit = false
        private var lastVisionSampleTime: TimeInterval = 0

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black

            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = view.bounds
            view.layer.addSublayer(layer)
            previewLayer = layer

            sessionQueue.async { [weak self] in
                self?.configureAndStartSession()
            }
        }

        private func configureAndStartSession() {
            guard let device = LiveCameraQRPreview.discoverBestCamera(),
                  let videoInput = try? AVCaptureDeviceInput(device: device) else {
                return
            }

            session.beginConfiguration()
            if session.canSetSessionPreset(.hd1920x1080) {
                session.sessionPreset = .hd1920x1080
            } else if session.canSetSessionPreset(.high) {
                session.sessionPreset = .high
            }

            if session.canAddInput(videoInput) {
                session.addInput(videoInput)
                activeDevice = device
            }

            if (try? device.lockForConfiguration()) != nil {
                if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if device.isAutoFocusRangeRestrictionSupported {
                    device.autoFocusRangeRestriction = .near
                }
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            }

            // 1. Hardware Metadata QR Detector
            let metadataOutput = AVCaptureMetadataOutput()
            if session.canAddOutput(metadataOutput) {
                session.addOutput(metadataOutput)
                metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
                if metadataOutput.availableMetadataObjectTypes.contains(.qr) {
                    metadataOutput.metadataObjectTypes = [.qr]
                }
            }

            // 2. Vision Frame Fallback Detector (for dense, angled, or dark-screen QR codes)
            let videoDataOutput = AVCaptureVideoDataOutput()
            videoDataOutput.alwaysDiscardsLateVideoFrames = true
            if session.canAddOutput(videoDataOutput) {
                session.addOutput(videoDataOutput)
                videoDataOutput.setSampleBufferDelegate(self, queue: visionQueue)
            }

            session.commitConfiguration()
            session.startRunning()

            let torchSupported = device.hasTorch && device.isTorchAvailable
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.onTorchAvailability?(torchSupported)
                self.setupRotationCoordinator(for: device)
            }
        }

        private func setupRotationCoordinator(for device: AVCaptureDevice) {
            guard let layer = previewLayer else { return }
            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
            rotationCoordinator = coordinator
            applyPreviewRotation(coordinator.videoRotationAngleForHorizonLevelPreview)
            rotationObservation = coordinator.observe(
                \.videoRotationAngleForHorizonLevelPreview,
                options: [.new]
            ) { [weak self] coord, _ in
                let angle = coord.videoRotationAngleForHorizonLevelPreview
                DispatchQueue.main.async {
                    self?.applyPreviewRotation(angle)
                }
            }
        }

        private func applyPreviewRotation(_ angle: CGFloat) {
            guard let conn = previewLayer?.connection,
                  conn.isVideoRotationAngleSupported(angle) else {
                return
            }
            conn.videoRotationAngle = angle
        }

        func setTorch(enabled: Bool) {
            sessionQueue.async { [weak self] in
                guard let device = self?.activeDevice,
                      device.hasTorch,
                      device.isTorchAvailable else {
                    return
                }
                let targetMode: AVCaptureDevice.TorchMode = enabled ? .on : .off
                guard device.torchMode != targetMode else { return }
                if (try? device.lockForConfiguration()) != nil {
                    if enabled {
                        try? device.setTorchModeOn(level: 0.75)
                    } else {
                        device.torchMode = .off
                    }
                    device.unlockForConfiguration()
                }
            }
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            previewLayer?.frame = view.bounds
            if let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelPreview {
                applyPreviewRotation(angle)
            }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            rotationObservation?.invalidate()
            rotationObservation = nil
            sessionQueue.async { [weak self] in
                guard let self else { return }
                if let device = self.activeDevice, device.hasTorch, device.torchMode == .on {
                    if (try? device.lockForConfiguration()) != nil {
                        device.torchMode = .off
                        device.unlockForConfiguration()
                    }
                }
                if self.session.isRunning {
                    self.session.stopRunning()
                }
            }
        }

        private func emitOnce(_ value: String) {
            stateLock.lock()
            let alreadyEmitted = didEmit
            if !alreadyEmitted {
                didEmit = true
            }
            stateLock.unlock()
            guard !alreadyEmitted else { return }

            sessionQueue.async { [weak self] in
                self?.session.stopRunning()
            }
            DispatchQueue.main.async { [weak self] in
                self?.onFoundCode?(value)
            }
        }

        func metadataOutput(
            _ output: AVCaptureMetadataOutput,
            didOutput metadataObjects: [AVMetadataObject],
            from connection: AVCaptureConnection
        ) {
            guard let readable = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
                  let value = readable.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else {
                return
            }
            emitOnce(value)
        }

        func captureOutput(
            _ output: AVCaptureOutput,
            didOutput sampleBuffer: CMSampleBuffer,
            from connection: AVCaptureConnection
        ) {
            let now = CACurrentMediaTime()
            guard now - lastVisionSampleTime >= 0.28 else { return }
            stateLock.lock()
            let done = didEmit
            stateLock.unlock()
            guard !done else { return }
            lastVisionSampleTime = now

            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let req = VNDetectBarcodesRequest()
            req.symbologies = [.qr]
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
            if (try? handler.perform([req])) != nil,
               let payload = req.results?.compactMap(\.payloadStringValue).first(where: { !$0.isEmpty }) {
                emitOnce(payload)
            }
        }
    }
}
#endif
