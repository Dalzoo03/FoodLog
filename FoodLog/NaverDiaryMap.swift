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
    var selectedRestaurantID: UUID? = nil
    var topContentInset: CGFloat = 0
    /// Height of floating controls over the map's bottom edge; keeps pins and the NAVER logo clear of them.
    var bottomContentInset: CGFloat = 0
    var userCoordinate: CLLocationCoordinate2D?
    var selectedPoint: CLLocationCoordinate2D?
    var onSelect: (UUID) -> Void = { _ in }
    /// Tapped a cluster marker that merges several nearby places (ids in pin order).
    var onSelectCluster: ([UUID]) -> Void = { _ in }
    var onTap: ((CLLocationCoordinate2D) -> Void)?
    var onUserMove: () -> Void = {}
    @Environment(\.colorScheme) private var appearance

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> PinMapView {
        let map = PinMapView(frame: .zero)
        // Always Korean labels, even when the device language is English.
        map.mapView.locale = "ko"
        context.coordinator.container = map
        map.mapView.touchDelegate = context.coordinator
        map.mapView.addCameraDelegate(delegate: context.coordinator)
        map.mapView.addRenderDelegate(delegate: context.coordinator)
        map.accessibilityValue = "지도 불러오는 중"
        map.accessibilityIdentifier = onTap == nil ? "방문 지도" : "가게 위치 선택 지도"
        return map
    }
    func updateUIView(_ map: PinMapView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.container = map
        map.hasUserCoordinate = userCoordinate != nil
        map.mapView.isNightModeEnabled = appearance == .dark
        map.topContentInset = topContentInset
        map.bottomContentInset = bottomContentInset
        map.syncContentInset()
        let signature = groups.flatMap { group in group.places.map { place in
            "\(place.id):\(place.restaurant.updatedAt.timeIntervalSince1970):\(place.visitCount):\(place.includesSimulation)"
        }} + ["\(String(describing: selectedRestaurantID))", "\(String(describing: selectedPoint))", "\(String(describing: userCoordinate))", "\(appearance == .dark)"]
        if signature != context.coordinator.pinSignature {
            context.coordinator.pinSignature = signature
            map.pins.forEach { $0.button.removeFromSuperview() }; map.pins = []
            map.placeGroups = groups
            map.makeClusterButton = { [weak coordinator = context.coordinator] members in
                coordinator?.parent.clusterButton(members, coordinator: coordinator) ?? UIButton()
            }
            map.resetClusters()
            if let selectedPoint {
                map.addPin(pinButton(title: nil, systemImage: "checkmark", savedOnly: false, selected: true), coordinate: selectedPoint)
            }
            if let userCoordinate {
                let dot = UIButton(frame: CGRect(x: 0, y: 0, width: 22, height: 22))
                dot.backgroundColor = .systemBlue; dot.layer.cornerRadius = 11; dot.layer.borderWidth = 3; dot.layer.borderColor = UIColor.white.cgColor
                dot.layer.shadowColor = UIColor.black.cgColor; dot.layer.shadowOpacity = 0.25; dot.layer.shadowRadius = 4; dot.layer.shadowOffset = CGSize(width: 0, height: 2)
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
    /// One marker for a set of screen-overlapping pin groups: a teardrop for one place, a count bubble otherwise.
    fileprivate func clusterButton(_ members: [MapPinGroup], coordinator currentCoordinator: Coordinator?) -> UIButton {
        let places = members.flatMap(\.places)
        let primary = places[0]
        let isSelected = selectedRestaurantID.map { id in places.contains(where: { $0.id == id }) } ?? false
        let isSavedOnly = places.count == 1 && primary.visitCount == 0
        let button = places.count > 1
            ? pinButton(title: "\(places.count)", systemImage: nil, savedOnly: false, selected: isSelected)
            : pinButton(title: nil, systemImage: isSavedOnly ? "bookmark.fill" : "fork.knife", savedOnly: isSavedOnly, selected: isSelected)
        let simulated = places.contains(where: \.includesSimulation)
        button.accessibilityIdentifier = "지도 핀 \(primary.restaurant.name)"
        button.accessibilityLabel = (places.count > 1 ? "가게 \(places.count)곳 묶음: " : "")
            + places.map { "\($0.restaurant.name), " + ($0.visitCount == 0 ? "저장한 가게, 방문 기록 없음" : "방문 \($0.visitCount)회") }.joined(separator: ", ")
            + (simulated ? ", 모의 기록 포함" : "")
        if simulated {
            let badge = UILabel(frame: CGRect(x: (button.bounds.width - 40) / 2, y: -16, width: 40, height: 18))
            badge.text = "모의"; badge.textAlignment = .center; badge.font = .systemFont(ofSize: 11, weight: .semibold)
            badge.backgroundColor = .systemOrange; badge.textColor = .black; badge.layer.cornerRadius = 7; badge.clipsToBounds = true
            button.addSubview(badge)
        }
        if places.count > 1 {
            let ids = places.map(\.id)
            button.addAction(UIAction { [weak coordinator = currentCoordinator] _ in coordinator?.parent.onSelectCluster(ids) }, for: .touchUpInside)
        } else {
            button.addAction(UIAction { [weak coordinator = currentCoordinator] _ in coordinator?.parent.onSelect(primary.id) }, for: .touchUpInside)
        }
        return button
    }
    private func pinButton(title: String?, systemImage: String?, savedOnly: Bool, selected: Bool) -> UIButton {
        let image = PinImageCache.image(PinImageCache.Key(title: title, symbol: systemImage, savedOnly: savedOnly,
                                                          selected: selected, dark: appearance == .dark))
        let button = UIButton(frame: CGRect(origin: .zero, size: image.size))
        button.setImage(image, for: .normal)
        button.adjustsImageWhenHighlighted = false
        if title == nil { button.accessibilityHint = PinImageCache.tipHint }
        return button
    }
    final class Coordinator: NSObject, NMFMapViewCameraDelegate, NMFMapViewTouchDelegate, NMFMapViewRenderDelegate {
        var parent: NaverDiaryMap
        weak var container: PinMapView?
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
            container?.positionPins()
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
            container?.positionPins()
            if let container {
                container.renderReady = stable && fully
                container.refreshAccessibilityStatus()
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

private final class PinOverlayView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

final class PinMapView: UIView {
    let mapView = NMFMapView(frame: .zero)
    private let pinOverlay = PinOverlayView(frame: .zero)
    var pins: [(button: UIButton, coordinate: CLLocationCoordinate2D)] = []
    /// Restaurant pin groups, re-clustered in screen space whenever the camera moves.
    var placeGroups: [MapPinGroup] = []
    var makeClusterButton: ([MapPinGroup]) -> UIButton = { _ in UIButton() }
    private var clusters: [[Int]] = []
    private var clusterPins: [(button: UIButton, coordinate: CLLocationCoordinate2D)] = []
    var hasUserCoordinate = false
    var renderReady = false
    var bottomContentInset: CGFloat = 0
    var topContentInset: CGFloat = 0
    var requestedCamera: DiaryMapCamera?
    var userControlled = false
    var needsCameraUpdate = false
    private var previousSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pinOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pinOverlay.backgroundColor = .clear
        addSubview(mapView)
        addSubview(pinOverlay)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func addPin(_ button: UIButton, coordinate: CLLocationCoordinate2D) {
        pins.append((button, coordinate))
        pinOverlay.addSubview(button)
    }
    func syncContentInset() {
        let top = min(topContentInset, max(0, bounds.height - 100))
        let bottom = min(bottomContentInset, max(0, bounds.height - top - 100))
        let logoMargin = UIEdgeInsets(top: 0, left: 0, bottom: bottom, right: 0)
        if mapView.logoMargin != logoMargin { mapView.logoMargin = logoMargin }
        if mapView.contentInset.top != top || mapView.contentInset.bottom != bottom {
            mapView.contentInset = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
            if !userControlled { needsCameraUpdate = true }
        }
    }
    func refreshAccessibilityStatus() {
        accessibilityValue = (renderReady ? "지도 준비 완료" : "지도 불러오는 중")
            + (hasUserCoordinate ? " · 마지막으로 확인한 내 위치 표시" : "")
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        mapView.frame = bounds
        pinOverlay.frame = bounds
        mapView.layoutIfNeeded()
        syncContentInset()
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
            mapView.moveCamera(NMFCameraUpdate(scrollTo: NMGLatLng(lat: region.center.latitude, lng: region.center.longitude), zoomTo: zoom))
        } else if west >= -180 && east <= 180 {
            let area = NMGLatLngBounds(southWest: NMGLatLng(lat: max(-85, region.center.latitude - region.span.latitudeDelta / 2), lng: west),
                                       northEast: NMGLatLng(lat: min(85, region.center.latitude + region.span.latitudeDelta / 2), lng: east))
            mapView.moveCamera(NMFCameraUpdate(fit: area, padding: min(64, min(bounds.width, bounds.height) / 4)))
        } else {
            // Preserve the short arc across the date line; ordinary views use the SDK's Mercator fit.
            let span = max(region.span.longitudeDelta, region.span.latitudeDelta * bounds.width / bounds.height / max(0.01, cos(region.center.latitude * .pi / 180)))
            let zoom = min(mapView.maxZoomLevel, max(mapView.minZoomLevel, log2(360 * bounds.width / 512 / max(0.001, span))))
            mapView.moveCamera(NMFCameraUpdate(scrollTo: NMGLatLng(lat: region.center.latitude, lng: region.center.longitude), zoomTo: zoom))
        }
    }

    func resetClusters() {
        clusterPins.forEach { $0.button.removeFromSuperview() }
        clusterPins = []; clusters = []
    }
    private func refreshClusters() {
        let points = placeGroups.map { mapView.projection.point(from: NMGLatLng(lat: $0.coordinate.latitude, lng: $0.coordinate.longitude)) }
        let next = PinClusterer.cluster(points)
        guard next != clusters || clusterPins.isEmpty != placeGroups.isEmpty else { return }
        resetClusters()
        clusters = next
        for members in next {
            let groups = members.map { placeGroups[$0] }
            let button = makeClusterButton(groups)
            clusterPins.append((button, groups[0].coordinate))
            // Restaurant pins sit below the selection marker and user dot.
            pinOverlay.insertSubview(button, at: 0)
        }
    }

    func positionPins() {
        refreshClusters()
        for pin in clusterPins + pins {
            let point = mapView.projection.point(from: NMGLatLng(lat: pin.coordinate.latitude, lng: pin.coordinate.longitude))
            pin.button.isHidden = !point.x.isFinite || !point.y.isFinite || !bounds.insetBy(dx: -30, dy: -30).contains(point)
            if !pin.button.isHidden {
                // Teardrop pins carry their tip at the bottom edge; bubbles and dots are centered.
                let tipped = pin.button.accessibilityHint == PinImageCache.tipHint
                pin.button.center = tipped ? CGPoint(x: point.x, y: point.y - pin.button.bounds.height / 2 + PinImageCache.margin) : point
                // Keep NAVER attribution visible and tappable even when a pin is dragged over it.
                pin.button.isHidden = pin.button.frame.intersects(CGRect(x: 0, y: max(0, bounds.height - 38), width: 140, height: 38))
            }
        }
    }
}

/// Rendered marker bitmaps, cached per style so rebuilding pins on scroll/zoom never redraws them.
@MainActor enum PinImageCache {
    struct Key: Hashable { let title: String?; let symbol: String?; let savedOnly: Bool; let selected: Bool; let dark: Bool }
    private static var cache: [Key: UIImage] = [:]
    static let olive = UIColor(red: 0x2E / 255, green: 0x7D / 255, blue: 0x4F / 255, alpha: 1)   // fresh green #2E7D4F
    static let cream = UIColor.white                                                              // saved-only pin body
    static let sage = UIColor(red: 0xE8 / 255, green: 0x6A / 255, blue: 0x33 / 255, alpha: 1)   // coral #E86A33 halo

    static func image(_ key: Key) -> UIImage {
        if let hit = cache[key] { return hit }
        let made = render(key)
        cache[key] = made
        return made
    }
    static var count: Int { cache.count }

    static let margin: CGFloat = 6                         // room for the drop shadow
    static let tipHint = "가게 위치 핀"

    private static func render(_ key: Key) -> UIImage {
        key.title == nil ? renderDrop(key) : renderBubble(key)
    }
    /// Slim teardrop: round head, pointed tail at the bottom centre.
    private static func renderDrop(_ key: Key) -> UIImage {
        let head: CGFloat = key.selected ? 40 : 32
        let tail: CGFloat = key.selected ? 12 : 10
        let size = CGSize(width: head + margin * 2, height: head + tail + margin * 2)
        let fill = key.selected ? sage : (key.savedOnly ? cream : olive)
        let stroke = key.savedOnly && !key.selected ? olive : UIColor.white
        let ink = key.savedOnly && !key.selected ? olive : UIColor.white
        return UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            let r = head / 2, cx = size.width / 2, cy = margin + r
            let tip = CGPoint(x: cx, y: margin + head + tail)
            let path = UIBezierPath()
            // Tangent lines from the tip to the head circle make a smooth drop outline.
            let d = tip.y - cy, a = asin(min(1, r / d))
            path.addArc(withCenter: CGPoint(x: cx, y: cy), radius: r, startAngle: .pi / 2 + a, endAngle: .pi / 2 - a + 2 * .pi, clockwise: true)
            path.addLine(to: tip); path.close()
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 2), blur: key.selected ? 7 : 4,
                         color: UIColor.black.withAlphaComponent(key.selected ? 0.3 : 0.2).cgColor)
            fill.setFill(); path.fill()
            cg.restoreGState()
            stroke.setStroke(); path.lineWidth = key.savedOnly && !key.selected ? 2 : 2.5; path.stroke()
            if let symbol = key.symbol,
               let glyph = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: key.selected ? 16 : 13, weight: .semibold))?
                .withTintColor(ink, renderingMode: .alwaysOriginal) {
                glyph.draw(at: CGPoint(x: cx - glyph.size.width / 2, y: cy - glyph.size.height / 2))
            }
        }
    }
    /// Cluster bubble: green circle with a white ring and the place count; coral when it holds the selection.
    private static func renderBubble(_ key: Key) -> UIImage {
        let body: CGFloat = key.selected ? 44 : 38
        let side = body + margin * 2
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let circle = CGRect(x: margin, y: margin, width: body, height: body)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 2), blur: 5, color: UIColor.black.withAlphaComponent(0.25).cgColor)
            (key.selected ? sage : olive).setFill(); cg.fillEllipse(in: circle)
            cg.restoreGState()
            UIColor.white.setStroke(); cg.setLineWidth(3); cg.strokeEllipse(in: circle.insetBy(dx: 1.5, dy: 1.5))
            let title = key.title ?? ""
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 16, weight: .bold), .foregroundColor: UIColor.white]
            let size = (title as NSString).size(withAttributes: attributes)
            (title as NSString).draw(at: CGPoint(x: circle.midX - size.width / 2, y: circle.midY - size.height / 2), withAttributes: attributes)
        }
    }
}
