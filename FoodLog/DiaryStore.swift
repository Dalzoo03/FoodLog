import Foundation
import SwiftData
import Observation

@MainActor @Observable final class DiaryStore {
    let container: ModelContainer
    let context: ModelContext

    init(container: ModelContainer) {
        self.container = container
        self.context = ModelContext(container)
        self.context.autosaveEnabled = false
    }
    func restaurants() throws -> [Restaurant] { try context.fetch(FetchDescriptor<Restaurant>(sortBy: [SortDescriptor(\.name)])) }
    func visits() throws -> [Visit] { try context.fetch(FetchDescriptor<Visit>(sortBy: [SortDescriptor(\.visitedAt, order: .reverse)])) }
    func candidates() throws -> [VisitCandidate] { try context.fetch(FetchDescriptor<VisitCandidate>(sortBy: [SortDescriptor(\.detectedAt, order: .reverse)])) }
    func sessions() throws -> [RegionSession] { try context.fetch(FetchDescriptor<RegionSession>()) }
    func attempts() throws -> [NotificationAttempt] { try context.fetch(FetchDescriptor<NotificationAttempt>()) }

    func restaurant(_ id: UUID) throws -> Restaurant? {
        var descriptor = FetchDescriptor<Restaurant>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
    private func visit(_ id: UUID) throws -> Visit? {
        var descriptor = FetchDescriptor<Visit>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func commit<T>(_ change: () throws -> T) throws -> T {
        do {
            let result = try change()
            try context.save()
            return result
        } catch {
            context.rollback()
            throw error
        }
    }
    func saveRestaurant(id: UUID, name: String, address: String, latitude: String, longitude: String) throws -> Restaurant {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...100).contains(trimmed.count) else { throw DiaryError.invalid("가게 이름을 1~100자로 입력해 주세요.") }
        let lat = latitude.trimmingCharacters(in: .whitespacesAndNewlines)
        let lon = longitude.trimmingCharacters(in: .whitespacesAndNewlines)
        var parsedLat: Double?, parsedLon: Double?
        if !lat.isEmpty || !lon.isEmpty {
            guard let a = Double(lat), let b = Double(lon), a.isFinite, b.isFinite,
                  (-90...90).contains(a), (-180...180).contains(b) else {
                throw DiaryError.invalid("위도(-90~90)와 경도(-180~180)를 함께 입력해 주세요.")
            }
            parsedLat = a; parsedLon = b
        }
        return try commit {
            let place = try restaurant(id) ?? Restaurant(id: id, name: trimmed, address: address, latitude: parsedLat, longitude: parsedLon)
            if place.modelContext == nil { context.insert(place) }
            if place.latitude != parsedLat || place.longitude != parsedLon {
                for session in try sessions() where session.restaurantID == id && !session.isSimulated && session.state == "open" {
                    session.state = "closed"; session.exitedAt = .now
                }
            }
            place.name = trimmed; place.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
            place.latitude = parsedLat; place.longitude = parsedLon; place.updatedAt = .now
            if parsedLat == nil { place.monitoringEnabled = false }
            return place
        }
    }
    func setMonitoredRestaurant(_ id: UUID?) throws {
        try commit {
            let places = try restaurants()
            if let id {
                guard let place = places.first(where: { $0.id == id }), place.latitude != nil, place.longitude != nil else {
                    throw DiaryError.invalid("자동 감지를 사용하려면 가게 좌표가 필요해요.")
                }
            }
            for place in places { place.monitoringEnabled = place.id == id }
            // Stop old sessions when switching targets; keep already saved candidates available.
            for session in try sessions() where !session.isSimulated && session.restaurantID != id && session.state == "open" {
                session.state = "closed"; session.exitedAt = .now
            }
        }
    }
    private func validateVisit(restaurantID: UUID, visitedAt: Date, memo: String, now: Date) throws {
        guard try restaurant(restaurantID) != nil else { throw DiaryError.invalid("가게를 먼저 선택해 주세요.") }
        guard visitedAt <= now else { throw DiaryError.invalid("방문일은 현재보다 미래로 저장할 수 없어요.") }
        guard memo.count <= 2000 else { throw DiaryError.invalid("메모는 2,000자까지 입력할 수 있어요.") }
    }
    func saveVisit(id: UUID, restaurantID: UUID, visitedAt: Date, memo: String, photos: [VisitPhotoDraft]? = nil,
                   companions: String = "", menu: String = "", now: Date = .now) throws -> Visit {
        try validateVisit(restaurantID: restaurantID, visitedAt: visitedAt, memo: memo, now: now)
        let companions = companions.trimmingCharacters(in: .whitespacesAndNewlines)
        let menu = menu.trimmingCharacters(in: .whitespacesAndNewlines)
        guard companions.count <= 200, menu.count <= 200 else { throw DiaryError.invalid("누구랑·메뉴는 200자까지 입력할 수 있어요.") }
        if let photos { try VisitPhotoImport.validate(photos) }
        return try commit {
            let visit = try self.visit(id) ?? Visit(id: id, restaurantID: restaurantID, visitedAt: visitedAt, memo: memo, source: "manual")
            if visit.modelContext == nil { context.insert(visit) }
            visit.restaurantID = restaurantID; visit.visitedAt = visitedAt; visit.memo = memo; visit.updatedAt = now
            visit.companions = companions; visit.menu = menu
            if let photos { try replacePhotos(photos, for: id) }
            let linkedID: UUID? = id
            let linked = FetchDescriptor<VisitCandidate>(predicate: #Predicate { $0.confirmedVisitID == linkedID })
            for candidate in try context.fetch(linked) { candidate.selectedRestaurantID = restaurantID }
            return visit
        }
    }
    @discardableResult
    func receiveEntry(restaurantID: UUID, now: Date = .now, simulated: Bool = false) throws -> VisitCandidate? {
        guard let place = try restaurant(restaurantID),
              simulated || place.monitoringEnabled else { return nil }
        return try commit {
            expireCandidates(now: now, candidates: try candidates())
            let allSessions = try sessions()
            var open: RegionSession?
            for session in allSessions where session.restaurantID == restaurantID && session.isSimulated == simulated && session.state == "open" {
                if now.timeIntervalSince(session.enteredAt) >= CandidatePolicy.staleInterval { session.state = "stale" }
                else { open = session }
            }
            let pending = try candidates().first { $0.proposedRestaurantID == restaurantID && $0.isSimulated == simulated && $0.status == "pending" }
            if open != nil {
                pending?.lastDetectedAt = now
                return nil
            }
            let session = RegionSession(restaurantID: restaurantID, now: now, simulated: simulated)
            context.insert(session)
            if let pending { pending.lastDetectedAt = now; return nil }
            let candidate = VisitCandidate(restaurantID: restaurantID, sessionID: session.id, now: now, simulated: simulated)
            context.insert(candidate)
            return candidate
        }
    }
    func receiveExit(restaurantID: UUID, now: Date = .now, simulated: Bool = false) throws {
        try commit {
            for session in try sessions() where session.restaurantID == restaurantID && session.isSimulated == simulated && session.state == "open" {
                session.state = "closed"; session.exitedAt = now
            }
        }
    }
    /// A public-data pick from search: reuses a saved restaurant with the same name and address, else creates one.
    /// Only public-data fields reach here; NAVER results are never stored.
    // MARK: Auto visit (dwell) events
    func dwellEvents() throws -> [DwellEvent] {
        try context.fetch(FetchDescriptor<DwellEvent>(sortBy: [SortDescriptor(\.arrivalDate, order: .reverse)]))
    }
    func ignoredZones() throws -> [IgnoredZone] { try context.fetch(FetchDescriptor<IgnoredZone>()) }
    /// Stores a stay that passes DwellPolicy; returns nil when the policy rejects it.
    func recordDwell(_ sample: DwellSample, now: Date = .now) throws -> DwellEvent? {
        guard case .accept = DwellPolicy.evaluate(sample, ignoredZones: try ignoredZones(), existing: try dwellEvents()) else { return nil }
        return try commit {
            let event = DwellEvent(latitude: sample.latitude, longitude: sample.longitude, horizontalAccuracy: sample.horizontalAccuracy,
                                   arrivalDate: sample.arrivalDate, departureDate: sample.departureDate, receivedAt: now)
            context.insert(event)
            return event
        }
    }
    private func dwell(_ id: UUID) throws -> DwellEvent {
        let key = id
        guard let event = try context.fetch(FetchDescriptor<DwellEvent>(predicate: #Predicate { $0.id == key })).first else {
            throw DiaryError.invalid("이 체류 기록은 더 이상 없어요.")
        }
        return event
    }
    func dismissDwell(_ id: UUID) throws {
        try commit { try dwell(id).status = "dismissed" }
    }
    func confirmDwell(_ id: UUID, visitID: UUID) throws {
        try commit { let event = try dwell(id); event.status = "confirmed"; event.confirmedVisitID = visitID }
    }
    /// "이 위치 무시": remembers the zone (at least 150 m) and closes every pending stay inside it.
    @discardableResult
    func ignoreDwellLocation(_ id: UUID, label: String = "무시한 위치") throws -> IgnoredZone {
        try commit {
            let event = try dwell(id)
            let zone = IgnoredZone(label: label, latitude: event.latitude, longitude: event.longitude,
                                   radiusMeters: max(150, event.horizontalAccuracy))
            context.insert(zone)
            for other in try dwellEvents() where other.status == "pending"
                && DwellPolicy.distanceMeters(zone.latitude, zone.longitude, other.latitude, other.longitude) <= zone.radiusMeters {
                other.status = "dismissed"
            }
            return zone
        }
    }
    func restaurantFromPublic(name: String, address: String?, latitude: Double?, longitude: Double?) throws -> Restaurant {
        let key = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        let address = key(address ?? "")
        if let existing = try restaurants().first(where: { key($0.name) == key(name) && key($0.address) == address }) { return existing }
        let pair = latitude.flatMap { a in longitude.map { (a, $0) } }
        return try saveRestaurant(id: UUID(), name: name, address: address,
                                  latitude: pair.map { String($0.0) } ?? "", longitude: pair.map { String($0.1) } ?? "")
    }
    func confirm(candidateID: UUID, restaurantID: UUID, visitedAt: Date, memo: String, photos: [VisitPhotoDraft]? = nil,
                 companions: String = "", menu: String = "", now: Date = .now) throws -> Visit {
        guard let candidate = try candidates().first(where: { $0.id == candidateID }) else { throw DiaryError.invalid("이 후보는 더 이상 존재하지 않아요.") }
        if let existingID = candidate.confirmedVisitID {
            guard let visit = try self.visit(existingID) else { throw DiaryError.invalid("연결된 방문 기록이 삭제되었어요.") }
            return visit
        }
        guard candidate.status == "pending", now.timeIntervalSince(candidate.detectedAt) < CandidatePolicy.expiryInterval else {
            throw DiaryError.invalid("이미 처리했거나 보관 기간이 지난 후보예요.")
        }
        try validateVisit(restaurantID: restaurantID, visitedAt: visitedAt, memo: memo, now: now)
        if let photos { try VisitPhotoImport.validate(photos) }
        return try commit {
            let visit = Visit(id: UUID(), restaurantID: restaurantID, visitedAt: visitedAt, memo: memo, source: candidate.isSimulated ? "simulation" : "geofence")
            visit.companions = companions.trimmingCharacters(in: .whitespacesAndNewlines)
            visit.menu = menu.trimmingCharacters(in: .whitespacesAndNewlines)
            context.insert(visit)
            if let photos { try replacePhotos(photos, for: visit.id) }
            candidate.selectedRestaurantID = restaurantID; candidate.confirmedVisitID = visit.id; candidate.status = "confirmed"
            return visit
        }
    }
    func dismiss(candidateID: UUID, now: Date = .now) throws {
        try commit {
            if let item = try candidates().first(where: { $0.id == candidateID && $0.status == "pending" }) { item.status = "dismissed" }
        }
    }
    func reserveNotification(candidateID: UUID, now: Date = .now, calendar: Calendar = .current, otherAlertsToday: Int = 0) throws -> NotificationAttempt? {
        try commit {
            guard let candidate = try candidates().first(where: { $0.id == candidateID }),
                  CandidatePolicy.allowsNotification(candidate: candidate, attempts: try attempts(), visits: try visits(), now: now, calendar: calendar, otherAlertsToday: otherAlertsToday) else { return nil }
            let attempt = NotificationAttempt(candidate: candidate, now: now, calendar: calendar)
            context.insert(attempt)
            return attempt
        }
    }
    func finishNotification(_ id: UUID, errorCode: String?) throws {
        try commit {
            guard let attempt = try attempts().first(where: { $0.id == id }) else { return }
            attempt.status = errorCode == nil ? "requested" : "failed"; attempt.errorCode = errorCode
        }
    }
    func photos(for visitID: UUID) throws -> [VisitPhoto] {
        try context.fetch(FetchDescriptor<VisitPhoto>(predicate: #Predicate { $0.visitID == visitID }, sortBy: [SortDescriptor(\.position)]))
    }
    private func replacePhotos(_ drafts: [VisitPhotoDraft], for visitID: UUID) throws {
        let existing = try photos(for: visitID)
        let ids = Set(drafts.map(\.id))
        for photo in existing where !ids.contains(photo.id) { context.delete(photo) }
        for (index, draft) in drafts.enumerated() {
            let id = draft.id
            if try context.fetch(FetchDescriptor<VisitPhoto>(predicate: #Predicate { $0.id == id })).contains(where: { $0.visitID != visitID }) {
                throw DiaryError.invalid("다른 방문에 연결된 사진은 다시 선택해 주세요.")
            }
            if let photo = existing.first(where: { $0.id == draft.id }) {
                photo.position = index; photo.data = draft.data
            } else { context.insert(VisitPhoto(draft: draft, visitID: visitID, position: index)) }
        }
    }
    func deleteVisit(_ id: UUID) throws {
        try commit {
            for photo in try photos(for: id) { context.delete(photo) }
            for visit in try visits() where visit.id == id { context.delete(visit) }
        }
    }
    func deleteRestaurant(_ id: UUID) throws {
        try commit {
            for item in try visits() where item.restaurantID == id {
                for photo in try photos(for: item.id) { context.delete(photo) }
                context.delete(item)
            }
            for item in try candidates() where item.proposedRestaurantID == id || item.selectedRestaurantID == id { context.delete(item) }
            for item in try sessions() where item.restaurantID == id { context.delete(item) }
            for item in try attempts() where item.restaurantID == id { context.delete(item) }
            for item in try restaurants() where item.id == id { context.delete(item) }
        }
    }
    private func expireCandidates(now: Date, candidates: [VisitCandidate]) {
        for item in candidates where item.status == "pending" && now.timeIntervalSince(item.detectedAt) >= CandidatePolicy.expiryInterval { item.status = "expired" }
    }
    func maintain(now: Date = .now) throws {
        try commit {
            let items = try candidates()
            expireCandidates(now: now, candidates: items)
            for item in items where item.status != "confirmed" && item.status != "pending" && now.timeIntervalSince(item.lastDetectedAt) >= 30 * 86400 { context.delete(item) }
            for item in try sessions() {
                if item.state == "open", now.timeIntervalSince(item.enteredAt) >= CandidatePolicy.staleInterval { item.state = "stale" }
                if now.timeIntervalSince(item.enteredAt) >= 30 * 86400 { context.delete(item) }
            }
            for item in try attempts() where now.timeIntervalSince(item.reservedAt) >= 30 * 86400 { context.delete(item) }
        }
    }
}
