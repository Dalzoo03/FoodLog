import Foundation

enum CandidatePolicy {
    static let staleInterval: TimeInterval = 12 * 3600
    static let expiryInterval: TimeInterval = 14 * 86400

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.era, .year, .month, .day], from: date)
        return "\(c.era ?? 0)-\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
    static func allowsNotification(candidate: VisitCandidate, attempts: [NotificationAttempt], visits: [Visit], now: Date, calendar: Calendar) -> Bool {
        let hour = calendar.component(.hour, from: now)
        guard candidate.status == "pending", now.timeIntervalSince(candidate.detectedAt) < expiryInterval,
              hour >= 8, hour < 22,
              !attempts.contains(where: { $0.candidateID == candidate.id }) else { return false }
        let today = dayKey(now, calendar: calendar)
        // Count in the current zone as well so switching zones cannot reset today's budget.
        guard attempts.filter({ $0.localDateKey == today || calendar.isDate($0.reservedAt, inSameDayAs: now) }).count < 3 else { return false }
        guard !attempts.contains(where: {
            $0.restaurantID == candidate.proposedRestaurantID && now.timeIntervalSince($0.reservedAt) < 12 * 3600
        }) else { return false }
        return !visits.contains(where: {
            $0.restaurantID == candidate.proposedRestaurantID && $0.source == "manual" && abs(now.timeIntervalSince($0.visitedAt)) < 2 * 3600
        })
    }
}

enum DiaryError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}
