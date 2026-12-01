import CoreLocation

// Revisioned identifiers prevent a delayed callback for old coordinates from affecting the new region.
enum GeofenceRegion {
    static let prefix = "foodlog."
    static func make(for place: Restaurant, maximumRadius: Double) -> CLCircularRegion? {
        guard place.monitoringEnabled, let lat = place.latitude, let lon = place.longitude,
              lat.isFinite, lon.isFinite, CLLocationCoordinate2DIsValid(.init(latitude: lat, longitude: lon)),
              maximumRadius.isFinite, maximumRadius > 0 else { return nil }
        let radius = min(150, maximumRadius)
        let revision = [lat, lon, radius].map { String($0.bitPattern, radix: 16) }.joined(separator: ".")
        let region = CLCircularRegion(center: .init(latitude: lat, longitude: lon), radius: radius,
                                      identifier: prefix + place.id.uuidString + "." + revision)
        region.notifyOnEntry = true; region.notifyOnExit = true
        return region
    }
    static func restaurantID(from region: CLRegion) -> UUID? {
        guard region.identifier.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(region.identifier.dropFirst(prefix.count).prefix(36)))
    }
    static func matches(_ region: CLRegion, restaurant: Restaurant, maximumRadius: Double) -> Bool {
        guard let expected = make(for: restaurant, maximumRadius: maximumRadius),
              let circle = region as? CLCircularRegion else { return false }
        return circle.identifier == expected.identifier && circle.center.latitude == expected.center.latitude
            && circle.center.longitude == expected.center.longitude && circle.radius == expected.radius
    }
}
