import SwiftUI
import MapKit
import NMapsMap

struct DiaryMapCamera {
    var region: MKCoordinateRegion
    var positionedByUser = false
    var nativeZoom: Double?
    let requestID = UUID()
    static func region(_ region: MKCoordinateRegion) -> Self { Self(region: region) }
    static var automatic: Self { .region(.init(center: .init(latitude: 36.5, longitude: 127.8), span: .init(latitudeDelta: 6, longitudeDelta: 6))) }
}

// UIKit buttons keep custom pins accessible and provide a native menu for co-located places.
struct NaverDiaryMap: UIViewRepresentable {
    @Binding var camera: DiaryMapCamera
    var groups: [MapPinGroup] = []
    var topContentInset: CGFloat = 0
    var userCoordinate: CLLocationCoordinate2D?
    var selectedPoint: CLLocationCoordinate2D?
    var onSelect: (UUID) -> Void = { _ in }
    var onTap: ((CLLocationCoordinate2D) -> Void)?
    var onUserMove: () -> Void = {}
    @Environment(\.colorScheme) private var appearance

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> PinMapView {
        let map = PinMapView(frame: .zero)
        map.touchDelegate = context.coordinator
        map.addCameraDelegate(delegate: context.coordinator)
        map.addRenderDelegate(delegate: context.coordinator)
        map.accessibilityValue = "지도 불러오는 중"
        map.accessibilityIdentifier = onTap == nil ? "방문 지도" : "가게 위치 선택 지도"
        return map
    }
    func updateUIView(_ map: PinMapView, context: Context) {
        context.coordinator.parent = self
        map.hasUserCoordinate = userCoordinate != nil
        map.isNightModeEnabled = appearance == .dark
        let top = min(topContentInset, max(0, map.bounds.height - 100))
        if map.contentInset.top != top {
            map.contentInset = UIEdgeInsets(top: top, left: 0, bottom: 0, right: 0)
            if !camera.positionedByUser { map.needsCameraUpdate = true }
        }
        let signature = groups.flatMap { group in group.places.map { place in
            "\(place.id):\(place.restaurant.updatedAt.timeIntervalSince1970):\(place.visitCount):\(place.includesSimulation)"
        }} + ["\(String(describing: selectedPoint))", "\(String(describing: userCoordinate))"]
        if signature != context.coordinator.pinSignature {
            context.coordinator.pinSignature = signature
        map.pins.forEach { $0.button.removeFromSuperview() }; map.pins = []
        for group in groups {
            let button = pinButton(title: group.places.count > 1 ? "\(group.places.count)" : (group.primary.visitCount == 0 ? "♡" : "🍴"))
            let simulated = group.places.contains(where: \.includesSimulation)
            button.accessibilityIdentifier = "지도 핀 \(group.primary.restaurant.name)"
            button.accessibilityLabel = group.places.map { "\($0.restaurant.name), " + ($0.visitCount == 0 ? "저장한 가게, 방문 기록 없음" : "방문 \($0.visitCount)회") }.joined(separator: ", ") + (simulated ? ", 모의 기록 포함" : "")
            if simulated {
                let badge = UILabel(frame: CGRect(x: -4, y: -21, width: 56, height: 22))
                badge.text = "모의"; badge.textAlignment = .center; badge.font = .systemFont(ofSize: 12, weight: .semibold)
                badge.backgroundColor = .systemOrange; badge.textColor = .black; badge.layer.cornerRadius = 8; badge.clipsToBounds = true
                button.addSubview(badge)
            }
            if group.places.count > 1 {
                button.menu = UIMenu(children: group.places.map { place in
                    UIAction(title: place.restaurant.name + (place.restaurant.address.isEmpty ? "" : " · " + place.restaurant.address)) { _ in onSelect(place.id) }
                }); button.showsMenuAsPrimaryAction = true
            } else { button.addAction(UIAction { _ in onSelect(group.primary.id) }, for: .touchUpInside) }
            map.addPin(button, coordinate: group.coordinate)
        }
        if let selectedPoint { map.addPin(pinButton(title: "✓"), coordinate: selectedPoint) }
        if let userCoordinate {
            let dot = UIButton(frame: CGRect(x: 0, y: 0, width: 22, height: 22))
            dot.backgroundColor = .systemBlue; dot.layer.cornerRadius = 11; dot.layer.borderWidth = 3; dot.layer.borderColor = UIColor.white.cgColor
            dot.isUserInteractionEnabled = false; dot.isAccessibilityElement = true
            dot.accessibilityLabel = "마지막으로 확인한 내 위치"
            map.addPin(dot, coordinate: userCoordinate)
        }
        }
        if context.coordinator.appliedRequest != camera.requestID {
            context.coordinator.appliedRequest = camera.requestID
            map.requestedCamera = camera
            map.needsCameraUpdate = true
        }
        map.userControlled = camera.positionedByUser
        map.applyRequestedCamera()

        map.positionPins()
        map.refreshAccessibilityStatus()
    }
    private func pinButton(title: String) -> UIButton {
        let button = UIButton(frame: CGRect(x: 0, y: 0, width: 48, height: 48))
        button.setTitle(title, for: .normal); button.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        button.backgroundColor = UIColor(red: 0.247, green: 0.369, blue: 0.212, alpha: 1)
        button.layer.cornerRadius = 24; button.layer.borderColor = UIColor.white.cgColor; button.layer.borderWidth = 2
        return button
    }
    final class Coordinator: NSObject, NMFMapViewCameraDelegate, NMFMapViewTouchDelegate, NMFMapViewRenderDelegate {
        var parent: NaverDiaryMap
        var appliedRequest: UUID?
        var pinSignature: [String] = []
        init(_ parent: NaverDiaryMap) { self.parent = parent }
        func mapView(_ mapView: NMFMapView, cameraWillChangeByReason reason: Int, animated: Bool) {
            if reason == NMFMapChangedByGesture {
                parent.onUserMove()
                if !parent.camera.positionedByUser {
                    DispatchQueue.main.async { self.parent.camera.positionedByUser = true }
                }
            }
        }
        func mapView(_ mapView: NMFMapView, cameraIsChangingByReason reason: Int) {
            self.mapView(mapView, cameraDidChangeByReason: reason, animated: false)
        }
        func mapView(_ mapView: NMFMapView, cameraDidChangeByReason reason: Int, animated: Bool) {
            (mapView as? PinMapView)?.positionPins()
            guard reason == NMFMapChangedByGesture else { return }
            let position = mapView.cameraPosition, requestID = parent.camera.requestID
            DispatchQueue.main.async {
                guard self.parent.camera.requestID == requestID else { return }
                self.parent.camera.region.center = .init(latitude: position.target.lat, longitude: position.target.lng)
                self.parent.camera.nativeZoom = position.zoom
                self.parent.camera.positionedByUser = true
            }
        }
        func mapViewDidFinishRenderingFrame(_ mapView: NMFMapView, fully: Bool, stable: Bool) {
            (mapView as? PinMapView)?.positionPins()
            if let map = mapView as? PinMapView {
                map.renderReady = stable && fully
                map.refreshAccessibilityStatus()
            }
        }
        func mapView(_ mapView: NMFMapView, didTap symbol: NMFSymbol) -> Bool {
            guard let onTap = parent.onTap else { return false }
            onTap(.init(latitude: symbol.position.lat, longitude: symbol.position.lng)); return true
        }
        func mapView(_ mapView: NMFMapView, didTapMap latlng: NMGLatLng, point: CGPoint) {
            parent.onTap?(.init(latitude: latlng.lat, longitude: latlng.lng))
        }
    }
}

final class PinMapView: NMFMapView {
    var pins: [(button: UIButton, coordinate: CLLocationCoordinate2D)] = []
    func addPin(_ button: UIButton, coordinate: CLLocationCoordinate2D) { pins.append((button, coordinate)); addSubview(button) }
    var hasUserCoordinate = false
    var renderReady = false
    func refreshAccessibilityStatus() {
        accessibilityValue = (renderReady ? "지도 준비 완료" : "지도 불러오는 중")
            + (hasUserCoordinate ? " · 마지막으로 확인한 내 위치 표시" : "")
    }
    var requestedCamera: DiaryMapCamera?
    var userControlled = false
    var needsCameraUpdate = false
    private var previousSize: CGSize = .zero
    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != previousSize {
            previousSize = bounds.size
            if !userControlled { needsCameraUpdate = true }
        }
        applyRequestedCamera()
        positionPins()
    }
    func applyRequestedCamera() {
        guard needsCameraUpdate, bounds.width > 0, bounds.height > 0, let camera = requestedCamera else { return }
        needsCameraUpdate = false
        let region = camera.region
        let west = region.center.longitude - region.span.longitudeDelta / 2
        let east = region.center.longitude + region.span.longitudeDelta / 2
        if let zoom = camera.nativeZoom {
            moveCamera(NMFCameraUpdate(scrollTo: NMGLatLng(lat: region.center.latitude, lng: region.center.longitude), zoomTo: zoom))
        } else if west >= -180 && east <= 180 {
            let area = NMGLatLngBounds(southWest: NMGLatLng(lat: max(-85, region.center.latitude - region.span.latitudeDelta / 2), lng: west),
                                       northEast: NMGLatLng(lat: min(85, region.center.latitude + region.span.latitudeDelta / 2), lng: east))
            moveCamera(NMFCameraUpdate(fit: area, padding: min(64, min(bounds.width, bounds.height) / 4)))
        } else {
            // Preserve the short arc across the date line; ordinary views use the SDK's Mercator fit.
            let span = max(region.span.longitudeDelta, region.span.latitudeDelta * bounds.width / bounds.height / max(0.01, cos(region.center.latitude * .pi / 180)))
            let zoom = min(maxZoomLevel, max(minZoomLevel, log2(360 * bounds.width / 512 / max(0.001, span))))
            moveCamera(NMFCameraUpdate(scrollTo: NMGLatLng(lat: region.center.latitude, lng: region.center.longitude), zoomTo: zoom))
        }
    }

    func positionPins() {
        for pin in pins {
            let point = projection.point(from: NMGLatLng(lat: pin.coordinate.latitude, lng: pin.coordinate.longitude))
            pin.button.isHidden = !point.x.isFinite || !point.y.isFinite || !bounds.insetBy(dx: -30, dy: -30).contains(point)
            if !pin.button.isHidden {
                pin.button.center = point
                // Keep NAVER attribution visible and tappable even when a pin is dragged over it.
                pin.button.isHidden = pin.button.frame.intersects(CGRect(x: 0, y: max(0, bounds.height - 38), width: 140, height: 38))
            }
        }
    }
}
