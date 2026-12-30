import CoreLocation

private final class TestManager: CLLocationManager {
    var status: CLAuthorizationStatus = .notDetermined
    var asks = 0
    var fixes = 0
    override var authorizationStatus: CLAuthorizationStatus { status }
    override func requestWhenInUseAuthorization() { asks += 1 }
    override func requestLocation() { fixes += 1 }
    override func stopUpdatingLocation() {}
}

@main
struct LocationChecks {
    @MainActor static func main() {
        let locator = CurrentLocation()
        let first = TestManager()
        var positions = [Point]()
        func collect(_ point: Point) { positions.append(point) }
        locator.request(using: { first }, collect)
        precondition(locator.busy && first.asks == 1 && first.fixes == 0)
        first.status = .authorizedAlways
        locator.locationManagerDidChangeAuthorization(first)
        locator.locationManagerDidChangeAuthorization(first)
        precondition(first.fixes == 1)
        let fix = CLLocation(latitude: 30, longitude: 120)
        locator.locationManager(first, didUpdateLocations: [fix])
        locator.locationManager(first, didUpdateLocations: [fix])
        precondition(positions == [Point(lat: 30, lon: 120)] && !locator.busy)

        let denied = TestManager()
        denied.status = .denied
        locator.request(using: { denied }, collect)
        precondition(!locator.busy && locator.needsSettings && locator.error != nil && denied.fixes == 0)

        let next = TestManager()
        next.status = .authorizedAlways
        locator.request(using: { next }, collect)
        locator.locationManager(first, didUpdateLocations: [fix])
        precondition(locator.busy && locator.error == nil)
        locator.cancel()
        locator.locationManager(next, didUpdateLocations: [fix])
        precondition(!locator.busy && positions.count == 1)

        locator.request(using: { next }, collect)
        let stale = CLLocation(coordinate: fix.coordinate, altitude: 0, horizontalAccuracy: 5,
                               verticalAccuracy: 5, timestamp: Date(timeIntervalSinceNow: -120))
        locator.locationManager(next, didUpdateLocations: [stale])
        precondition(!locator.busy && locator.error != nil && positions.count == 1)
        print("PASS: location authorization, denial, cancellation, duplicate and stale fixes")
    }
}
