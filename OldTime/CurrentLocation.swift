import CoreLocation
import Combine

/// One manager per user request. No location access when the editor opens.
@MainActor
final class CurrentLocation: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published private(set) var busy = false
    @Published var error: String?
    private(set) var needsSettings = false
    private var manager: CLLocationManager?
    private var completion: ((Point) -> Void)?
    private var timeout: Task<Void, Never>?
    private var requested = false

    func request(using makeManager: () -> CLLocationManager = { CLLocationManager() },
                 _ completion: @escaping (Point) -> Void) {
        guard !busy else { return }
        busy = true
        error = nil
        needsSettings = false
        self.completion = completion
        let manager = makeManager()
        self.manager = manager
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.delegate = self
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            locationManagerDidChangeAuthorization(manager)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager === self.manager else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            guard !requested else { return }
            requested = true
            manager.requestLocation()
            timeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(18)) } catch { return }
                self?.fail("定位超时，请重试或在地图上选点。")
            }
        case .notDetermined: break
        case .denied: denied()
        case .restricted: fail("设备限制了定位权限，请在地图上选点。")
        @unknown default: fail("定位暂不可用，请在地图上选点。")
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === self.manager else { return }
        guard let location = locations.last(where: {
            $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSinceNow) <= 60
                && CLLocationCoordinate2DIsValid($0.coordinate)
        }) else { fail("未获取到近期位置，请重试或在地图上选点。"); return }
        let callback = completion
        cancel()
        callback?(Point(lat: location.coordinate.latitude, lon: location.coordinate.longitude))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard manager === self.manager else { return }
        if (error as? CLError)?.code == .denied { denied() }
        else { fail("暂时无法定位，请重试或在地图上选点。") }
    }

    private func denied() {
        needsSettings = true
        fail("请在设置中开启定位服务并允许使用期间访问位置，也可以直接在地图上选点。")
    }

    private func fail(_ message: String) {
        cancel()
        error = message
    }

    func cancel() {
        timeout?.cancel()
        timeout = nil
        manager?.delegate = nil
        manager?.stopUpdatingLocation()
        manager = nil
        completion = nil
        requested = false
        busy = false
    }
}
