import Foundation

@MainActor enum NotificationCleanup {
    static func staleIDs(snapshot: () async throws -> [String], validIDs: () throws -> Set<String>) async rethrows -> [String] {
        let identifiers = try await snapshot()
        // Region events can create candidates while system notification queries suspend.
        let valid = try validIDs()
        return identifiers.filter { $0.hasPrefix("candidate-") && !valid.contains($0) }
    }
}
