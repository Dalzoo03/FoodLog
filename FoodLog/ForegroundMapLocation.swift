import CoreLocation
import Observation

@MainActor @Observable final class ForegroundMapLocation: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager: CLLocationManager
    private var waitingForAuthorization = false
    private var requested = false
    var authorization: CLAuthorizationStatus = .notDetermined
    var coordinate: CLLocationCoordinate2D?
    var fixSequence = 0
    var isLoading = false
    var message: String?
    var authorized: Bool { authorization == .authorizedWhenInUse || authorization == .authorizedAlways }

    init(manager: CLLocationManager = CLLocationManager()) {
        self.manager = manager
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorization = manager.authorizationStatus
        manager.delegate = self
    }
    func refreshAuthorization() {
        authorization = manager.authorizationStatus
        if !authorized {
            coordinate = nil
            if authorization != .notDetermined { cancel() }
        }
    }
    func cancel() {
        guard requested || isLoading || waitingForAuthorization else { return }
        requested = false; waitingForAuthorization = false; isLoading = false
        manager.stopUpdatingLocation()
    }
    func locate(requestPermission: Bool) {
        refreshAuthorization()
        guard !isLoading else { return }
        if authorized {
            requested = true; isLoading = true; message = nil
            // A single foreground fix; this manager never starts continuous GPS or background monitoring.
            manager.requestLocation()
        } else if authorization == .notDetermined {
            guard requestPermission else { return }
            requested = true; waitingForAuthorization = true; isLoading = true; message = nil
            manager.requestWhenInUseAuthorization()
        } else if requestPermission {
            message = "현재 위치 권한이 꺼져 있어요. 자동 감지 탭에서 설정을 열 수 있어요. 저장된 가게는 계속 볼 수 있어요."
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refreshAuthorization()
        guard requested else { return }
        if authorized, waitingForAuthorization {
            waitingForAuthorization = false
            manager.requestLocation()
        }
        else if !authorized && authorization != .notDetermined {
            requested = false; isLoading = false
            message = "현재 위치 없이도 저장된 가게와 리스트를 볼 수 있어요."
        }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard requested else { return }
        requested = false; isLoading = false
        guard authorized, let location = locations.last, location.horizontalAccuracy >= 0,
              CLLocationCoordinate2DIsValid(location.coordinate) else {
            message = "현재 위치를 확인하지 못했어요. 저장된 가게는 계속 볼 수 있어요."
            return
        }
        coordinate = location.coordinate; fixSequence += 1; message = nil
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard requested else { return }
        requested = false; isLoading = false
        message = "현재 위치를 가져오지 못했어요. 다시 시도하거나 저장된 가게를 확인해 주세요."
    }
}
