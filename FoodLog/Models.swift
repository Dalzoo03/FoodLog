import Foundation
import SwiftData

@Model final class Restaurant {
    @Attribute(.unique) var id: UUID
    var name: String
    var address: String
    var latitude: Double?
    var longitude: Double?
    var monitoringEnabled: Bool
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID, name: String, address: String, latitude: Double?, longitude: Double?) {
        self.id = id; self.name = name; self.address = address
        self.latitude = latitude; self.longitude = longitude
        self.monitoringEnabled = false; self.createdAt = .now; self.updatedAt = .now
    }
}

@Model final class Visit {
    @Attribute(.unique) var id: UUID
    var restaurantID: UUID
    var visitedAt: Date
    var visitTimeZoneID: String
    var memo: String
    var source: String
    var createdAt: Date
    var updatedAt: Date
    /// Who the user ate with (free text). Added in FoodLogSchemaV3.
    var companions: String = ""
    /// What the user ate (free text). Added in FoodLogSchemaV3.
    var menu: String = ""

    init(id: UUID, restaurantID: UUID, visitedAt: Date, memo: String, source: String) {
        self.id = id; self.restaurantID = restaurantID; self.visitedAt = visitedAt
        self.memo = memo; self.source = source; self.visitTimeZoneID = TimeZone.current.identifier
        self.createdAt = .now; self.updatedAt = .now
    }
}

@Model final class VisitCandidate {
    @Attribute(.unique) var id: UUID
    var proposedRestaurantID: UUID
    var selectedRestaurantID: UUID?
    var sessionID: UUID
    var detectedAt: Date
    var lastDetectedAt: Date
    var status: String
    var confirmedVisitID: UUID?
    var isSimulated: Bool

    init(restaurantID: UUID, sessionID: UUID, now: Date, simulated: Bool) {
        self.id = UUID(); self.proposedRestaurantID = restaurantID; self.sessionID = sessionID
        self.detectedAt = now; self.lastDetectedAt = now; self.status = "pending"; self.isSimulated = simulated
    }
}

@Model final class RegionSession {
    @Attribute(.unique) var id: UUID
    var restaurantID: UUID
    var enteredAt: Date
    var exitedAt: Date?
    var state: String
    var isSimulated: Bool

    init(restaurantID: UUID, now: Date, simulated: Bool) {
        self.id = UUID(); self.restaurantID = restaurantID; self.enteredAt = now
        self.state = "open"; self.isSimulated = simulated
    }
}

@Model final class NotificationAttempt {
    @Attribute(.unique) var id: UUID
    var candidateID: UUID
    var restaurantID: UUID
    var requestID: String
    var reservedAt: Date
    var localDateKey: String
    var timeZoneID: String
    var status: String
    var errorCode: String?

    init(candidate: VisitCandidate, now: Date, calendar: Calendar) {
        self.id = UUID(); self.candidateID = candidate.id; self.restaurantID = candidate.proposedRestaurantID
        self.requestID = "candidate-" + candidate.id.uuidString
        self.reservedAt = now; self.localDateKey = CandidatePolicy.dayKey(now, calendar: calendar)
        self.timeZoneID = calendar.timeZone.identifier; self.status = "reserved"
    }
}

/// A finished stay (CLVisit) that may have been a meal. Raw coordinates stay on this device only.
@Model final class DwellEvent {
    @Attribute(.unique) var id: UUID
    var latitude: Double
    var longitude: Double
    var horizontalAccuracy: Double
    var arrivalDate: Date
    var departureDate: Date
    var receivedAt: Date
    var status: String          // pending / confirmed / dismissed
    var confirmedVisitID: UUID?

    init(id: UUID = UUID(), latitude: Double, longitude: Double, horizontalAccuracy: Double,
         arrivalDate: Date, departureDate: Date, receivedAt: Date) {
        self.id = id; self.latitude = latitude; self.longitude = longitude
        self.horizontalAccuracy = horizontalAccuracy; self.arrivalDate = arrivalDate
        self.departureDate = departureDate; self.receivedAt = receivedAt; self.status = "pending"
    }
}

/// A place the user never wants meal prompts for (home, office).
@Model final class IgnoredZone {
    @Attribute(.unique) var id: UUID
    var label: String
    var latitude: Double
    var longitude: Double
    var radiusMeters: Double
    var createdAt: Date

    init(id: UUID = UUID(), label: String, latitude: Double, longitude: Double, radiusMeters: Double, createdAt: Date = .now) {
        self.id = id; self.label = label; self.latitude = latitude; self.longitude = longitude
        self.radiusMeters = radiusMeters; self.createdAt = createdAt
    }
}

enum FoodLogSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Restaurant.self, FoodLogSchemaV1.Visit.self, VisitCandidate.self, RegionSession.self, NotificationAttempt.self]
    }
    /// Frozen V1/V2 shape of `Visit` (no companions/menu) so old stores keep a matching schema hash.
    @Model final class Visit {
        @Attribute(.unique) var id: UUID
        var restaurantID: UUID
        var visitedAt: Date
        var visitTimeZoneID: String
        var memo: String
        var source: String
        var createdAt: Date
        var updatedAt: Date

        init(id: UUID, restaurantID: UUID, visitedAt: Date, memo: String, source: String) {
            self.id = id; self.restaurantID = restaurantID; self.visitedAt = visitedAt
            self.memo = memo; self.source = source; self.visitTimeZoneID = TimeZone.current.identifier
            self.createdAt = .now; self.updatedAt = .now
        }
    }
}
enum FoodLogSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(2, 0, 0) }
    static var models: [any PersistentModel.Type] { FoodLogSchemaV1.models + [VisitPhoto.self] }
}
/// Adds `Visit.companions` and `Visit.menu` (both default "").
enum FoodLogSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(3, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Restaurant.self, Visit.self, VisitCandidate.self, RegionSession.self, NotificationAttempt.self, VisitPhoto.self]
    }
}
/// Adds DwellEvent and IgnoredZone for auto visit detection.
enum FoodLogSchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(4, 0, 0) }
    static var models: [any PersistentModel.Type] { FoodLogSchemaV3.models + [DwellEvent.self, IgnoredZone.self] }
}
enum FoodLogMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [FoodLogSchemaV1.self, FoodLogSchemaV2.self, FoodLogSchemaV3.self, FoodLogSchemaV4.self]
    }
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: FoodLogSchemaV1.self, toVersion: FoodLogSchemaV2.self),
         .lightweight(fromVersion: FoodLogSchemaV2.self, toVersion: FoodLogSchemaV3.self),
         .lightweight(fromVersion: FoodLogSchemaV3.self, toVersion: FoodLogSchemaV4.self)]
    }
}
enum FoodLogData {
    static func container(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: FoodLogSchemaV4.self)
        let configuration: ModelConfiguration
        if let url {
            configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: FoodLogMigrationPlan.self, configurations: [configuration])
    }
}

extension Visit {
    var recordedTimeZone: TimeZone { TimeZone(identifier: visitTimeZoneID) ?? .current }
    func formatted(_ style: Date.FormatStyle) -> String {
        var style = style
        style.timeZone = recordedTimeZone
        return visitedAt.formatted(style)
    }
}
