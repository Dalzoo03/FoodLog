import Foundation

enum CandidatePolicy {
    static let staleInterval: TimeInterval = 12 * 3600
    static let expiryInterval: TimeInterval = 14 * 86400

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.era, .year, .month, .day], from: date)
        return "\(c.era ?? 0)-\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
    static func allowsNotification(candidate: VisitCandidate, attempts: [NotificationAttempt], visits: [Visit], now: Date, calendar: Calendar, otherAlertsToday: Int = 0) -> Bool {
        let hour = calendar.component(.hour, from: now)
        guard candidate.status == "pending", now.timeIntervalSince(candidate.detectedAt) < expiryInterval,
              hour >= 8, hour < 22,
              !attempts.contains(where: { $0.candidateID == candidate.id }) else { return false }
        let today = dayKey(now, calendar: calendar)
        // Count in the current zone as well so switching zones cannot reset today's budget.
        // Dwell prompts (otherAlertsToday) share the same 3-per-day budget.
        let regionToday = attempts.filter({ $0.localDateKey == today || calendar.isDate($0.reservedAt, inSameDayAs: now) }).count
        guard regionToday + otherAlertsToday < 3 else { return false }
        guard !attempts.contains(where: {
            $0.restaurantID == candidate.proposedRestaurantID && now.timeIntervalSince($0.reservedAt) < 12 * 3600
        }) else { return false }
        return !visits.contains(where: {
            $0.restaurantID == candidate.proposedRestaurantID && $0.source == "manual" && abs(now.timeIntervalSince($0.visitedAt)) < 2 * 3600
        })
    }
}

/// One finished stay as reported by CLVisit (or the DEBUG simulator).
struct DwellSample: Equatable {
    var latitude: Double
    var longitude: Double
    var horizontalAccuracy: Double
    var arrivalDate: Date
    var departureDate: Date
}

/// Pure rules for turning a CLVisit into a "식사하셨나요?" prompt (docs/decisions/0008).
enum DwellPolicy {
    static let minimumDuration: TimeInterval = 20 * 60
    static let maximumDuration: TimeInterval = 4 * 3600
    static let maximumAccuracy: Double = 150
    /// Same stay reported twice (CLVisit may redeliver after relaunch).
    static let duplicateWindow: TimeInterval = 10 * 60
    static let duplicateDistance: Double = 100

    enum Decision: Equatable { case accept(radiusMeters: Int), reject(Reason) }
    enum Reason: Equatable { case incomplete, tooShort, tooLong, inaccurate, ignoredZone, duplicate }

    static func searchRadius(accuracy: Double) -> Int { min(120, max(50, Int(accuracy.rounded()))) }

    static func distanceMeters(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let p1 = lat1 * .pi / 180, p2 = lat2 * .pi / 180
        let dp = p2 - p1, dl = (lon2 - lon1) * .pi / 180
        let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * 6_371_008.8 * asin(min(1, sqrt(a)))
    }

    static func evaluate(_ sample: DwellSample, ignoredZones: [IgnoredZone], existing: [DwellEvent]) -> Decision {
        guard sample.arrivalDate != .distantPast, sample.departureDate != .distantFuture,
              sample.latitude.isFinite, sample.longitude.isFinite else { return .reject(.incomplete) }
        let duration = sample.departureDate.timeIntervalSince(sample.arrivalDate)
        guard duration >= minimumDuration else { return .reject(.tooShort) }
        guard duration <= maximumDuration else { return .reject(.tooLong) }
        guard sample.horizontalAccuracy > 0, sample.horizontalAccuracy <= maximumAccuracy else { return .reject(.inaccurate) }
        if ignoredZones.contains(where: { distanceMeters($0.latitude, $0.longitude, sample.latitude, sample.longitude) <= $0.radiusMeters }) {
            return .reject(.ignoredZone)
        }
        if existing.contains(where: {
            abs($0.arrivalDate.timeIntervalSince(sample.arrivalDate)) < duplicateWindow
                && distanceMeters($0.latitude, $0.longitude, sample.latitude, sample.longitude) < duplicateDistance
        }) { return .reject(.duplicate) }
        return .accept(radiusMeters: searchRadius(accuracy: sample.horizontalAccuracy))
    }

    /// Shares the region-alert budget: 08–22 h, at most 3 meal prompts per local day.
    static func allowsNotification(now: Date, earlierToday: Int, calendar: Calendar) -> Bool {
        let hour = calendar.component(.hour, from: now)
        return hour >= 8 && hour < 22 && earlierToday < 3
    }
}

enum DiaryError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}
