import CoreLocation
import Foundation

/// Requests standard When-In-Use Location authorization on demand when the user clicks
/// "读取当前连接 Wi-Fi" or enables SSID-specific network rules on iOS, iPadOS, or macOS.
@MainActor
public final class WiFiSSIDLocationBridge: NSObject, @preconcurrency CLLocationManagerDelegate {
    public static let shared = WiFiSSIDLocationBridge()

    private let manager = CLLocationManager()
    private var pendingContinuations: [CheckedContinuation<CLAuthorizationStatus, Never>] = []

    private override init() {
        super.init()
        manager.delegate = self
    }

    public var authorizationStatus: CLAuthorizationStatus {
        manager.authorizationStatus
    }

    public var isAuthorizedForSSID: Bool {
        switch manager.authorizationStatus {
        case .authorizedAlways:
            return true
        #if os(iOS)
        case .authorizedWhenInUse:
            return true
        #endif
        default:
            return false
        }
    }

    /// Reads the current Wi-Fi SSID, requesting Location permission first if `.notDetermined` and SSID was redacted.
    public func readCurrentSSIDRequestingPermissionIfNeeded() async -> String? {
        let initial = await PhysicalNetworkObserver.inspectCurrentNow()
        if let ssid = initial.wifiSSID {
            return ssid
        }

        if manager.authorizationStatus == .notDetermined {
            _ = await withCheckedContinuation { (continuation: CheckedContinuation<CLAuthorizationStatus, Never>) in
                pendingContinuations.append(continuation)
                #if os(macOS)
                manager.requestAlwaysAuthorization()
                #else
                manager.requestWhenInUseAuthorization()
                #endif
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
            let retried = await PhysicalNetworkObserver.inspectCurrentNow()
            return retried.wifiSSID
        }

        return nil
    }

    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined else { return }
        let waiters = pendingContinuations
        pendingContinuations.removeAll()
        for waiter in waiters {
            waiter.resume(returning: status)
        }
    }
}
