package com.foodlog.backend;

import static com.foodlog.backend.ApiModels.*;
import java.nio.charset.StandardCharsets;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class PlaceStore {
    private final JdbcTemplate db;
    public PlaceStore(JdbcTemplate db) { this.db = db; }
    private static final String UPSERT_PUBLIC_PLACE = """
                    INSERT INTO public_place
                    (id, source, district_code, management_id, name, address, category, latitude, longitude,
                     business_status, source_updated_at, imported_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)
                    ON CONFLICT (id) DO UPDATE SET name=EXCLUDED.name, address=EXCLUDED.address,
                     category=EXCLUDED.category,
                     -- Incremental MOIS rows often omit coordinates; keep the known pair instead of erasing it.
                     latitude=COALESCE(EXCLUDED.latitude, public_place.latitude),
                     longitude=COALESCE(EXCLUDED.longitude, public_place.longitude),
                     business_status=EXCLUDED.business_status, source_updated_at=EXCLUDED.source_updated_at,
                     imported_at=EXCLUDED.imported_at
                    """;

    static void validateCoordinates(Double latitude, Double longitude) {
        if (latitude == null && longitude == null) return;
        if (latitude == null || longitude == null || !Double.isFinite(latitude) || !Double.isFinite(longitude)
                || latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180)
            throw new ApiException(400, "위도·경도를 함께 WGS84 범위로 입력해 주세요.");
    }

    @Transactional
    public int importCatalog(CatalogFile file) {
        var now = OffsetDateTime.now(ZoneOffset.UTC);
        var rows = new ArrayList<Object[]>(file.places().size());
        for (var p : file.places()) {
            validateCoordinates(p.latitude(), p.longitude());
            var id = UUID.nameUUIDFromBytes((p.source() + "\0" + p.districtCode().strip() + "\0"
                    + p.managementId().strip()).getBytes(StandardCharsets.UTF_8));
            rows.add(new Object[]{id, p.source().name(), p.districtCode().strip(), p.managementId().strip(),
                    p.name().strip(), p.address().strip(), p.category().strip(), p.latitude(), p.longitude(),
                    p.businessStatus().name(), p.sourceUpdatedAt().strip(), now});
        }
        // One JDBC batch per file chunk instead of one round trip per row (timings: docs/decisions/0004).
        db.batchUpdate(UPSERT_PUBLIC_PLACE, rows);
        return file.places().size();
    }

    /** Upserts every chunk in one transaction so a later bad chunk rolls back earlier ones. */
    @Transactional
    public int importCatalogs(List<CatalogFile> files) {
        int total = 0;
        for (var f : files) total += importCatalog(f);
        return total;
    }

    public List<PublicPlace> search(String query, boolean includeClosed) {
        if (query == null || query.isBlank() || query.length() > 100)
            throw new ApiException(400, "검색어를 1~100자로 입력해 주세요.");
        var sql = new StringBuilder("SELECT * FROM (SELECT * FROM public_place WHERE 1=1");
        var args = new ArrayList<Object>();
        if (!includeClosed) sql.append(" AND business_status='OPEN'");
        var tokens = java.util.Arrays.stream(query.strip().toLowerCase(java.util.Locale.ROOT).split("\\s+")).toList();
        for (String token : tokens) {
            // LIKE '%token%' is what the pg_trgm GIN index on search_text accelerates (3+ char tokens).
            sql.append(" AND search_text LIKE ? ESCAPE '\\'");
            args.add("%" + token.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%");
        }
        // Relevance: more query tokens in the name first, then names starting with the first token, then shorter names.
        // Address-only matches (e.g. "성수" in 성수동) still appear, after the name matches.
        // Filter first in a subquery so the ranking expressions run only on matching rows.
        sql.append(") m ORDER BY (");
        for (int i = 0; i < tokens.size(); i++) {
            sql.append(i == 0 ? "" : " + ").append("CASE WHEN strpos(lower(name), ?) > 0 THEN 1 ELSE 0 END");
            args.add(tokens.get(i));
        }
        sql.append(") DESC, CASE WHEN strpos(lower(name), ?) = 1 THEN 0 ELSE 1 END, LENGTH(name), name, address, id LIMIT 50");
        args.add(tokens.getFirst());
        // Trigram index lookup; 1-2 character tokens cannot use it and fall back to a scan (see docs/decisions/0004).
        return db.query(sql.toString(), (r, n) -> publicPlace(r), args.toArray());
    }

    public PublicPlace publicPlace(UUID id) {
        return db.query("SELECT * FROM public_place WHERE id=?", (r,n) -> publicPlace(r), id)
                .stream().findFirst().orElseThrow(() -> new ApiException(404, "공공 장소를 찾지 못했어요."));
    }

    @Transactional
    public Restaurant savePublic(UUID placeId) {
        // A catalog row is locked so simultaneous selection of the same place returns one saved restaurant.
        var locked = db.query("SELECT id FROM public_place WHERE id=? FOR UPDATE", (r,n) -> r.getObject(1, UUID.class), placeId);
        if (locked.isEmpty()) throw new ApiException(404, "공공 장소를 찾지 못했어요.");
        var p = publicPlace(placeId);
        var existing = db.query("SELECT * FROM restaurant WHERE public_place_id=?", (r,n) -> restaurant(r), placeId);
        if (!existing.isEmpty()) return existing.getFirst();
        var id = UUID.randomUUID();
        db.update("""
                INSERT INTO restaurant (id,origin,public_place_id,name,address,latitude,longitude,created_at)
                VALUES (?,'PUBLIC_DATA',?,?,?,?,?,?)
                """, id, placeId, p.name(), p.address(), p.latitude(), p.longitude(), OffsetDateTime.now(ZoneOffset.UTC));
        return restaurant(id);
    }

    public Restaurant saveManual(ManualRestaurant input) {
        validateCoordinates(input.latitude(), input.longitude());
        var id = UUID.randomUUID();
        db.update("""
                INSERT INTO restaurant (id,origin,name,address,latitude,longitude,created_at)
                VALUES (?,'MANUAL',?,?,?,?,?)
                """, id, input.name().strip(), input.address().strip(), input.latitude(), input.longitude(),
                OffsetDateTime.now(ZoneOffset.UTC));
        return restaurant(id);
    }

    public List<Restaurant> restaurants(int offset) {
        validateOffset(offset);
        return db.query("SELECT * FROM restaurant ORDER BY created_at DESC, id LIMIT 200 OFFSET ?", (r,n) -> restaurant(r), offset);
    }
    public Restaurant restaurant(UUID id) {
        return db.query("SELECT * FROM restaurant WHERE id=?", (r,n) -> restaurant(r), id)
                .stream().findFirst().orElseThrow(() -> new ApiException(404, "내 식당을 찾지 못했어요."));
    }
    public Restaurant updateManual(UUID id, ManualRestaurant input) {
        validateCoordinates(input.latitude(), input.longitude());
        restaurant(id);
        if (db.update("UPDATE restaurant SET name=?,address=?,latitude=?,longitude=? WHERE id=? AND origin='MANUAL'",
                input.name().strip(), input.address().strip(), input.latitude(), input.longitude(), id) == 0)
            throw new ApiException(409, "공공데이터 식당의 원천 정보는 직접 수정할 수 없어요.");
        return restaurant(id);
    }
    private static void validateOffset(int offset) {
        if (offset < 0) throw new ApiException(400, "offset은 0 이상이어야 합니다.");
    }
    @Transactional
    public void deleteRestaurant(UUID id) {
        restaurant(id);
        if (db.queryForObject("SELECT COUNT(*) FROM visit WHERE restaurant_id=?", Long.class, id) > 0)
            throw new ApiException(409, "방문 기록을 먼저 삭제해 주세요.");
        try {
            db.update("DELETE FROM restaurant WHERE id=?", id);
        } catch (org.springframework.dao.DataIntegrityViolationException e) {
            // A visit inserted after the count check still hits the FK; report it as the same conflict.
            throw new ApiException(409, "방문 기록을 먼저 삭제해 주세요.");
        }
    }
    public List<Visit> visits(UUID restaurantId, int offset) {
        validateOffset(offset);
        restaurant(restaurantId);
        return db.query("SELECT * FROM visit WHERE restaurant_id=? ORDER BY visited_on DESC, id LIMIT 200 OFFSET ?",
                (r,n) -> visit(r), restaurantId, offset);
    }
    public Visit createVisit(UUID restaurantId, VisitInput input) {
        restaurant(restaurantId);
        var id = UUID.randomUUID();
        var now = OffsetDateTime.now(ZoneOffset.UTC);
        db.update("INSERT INTO visit VALUES (?,?,?,?,?,?)", id, restaurantId, input.visitedOn(), input.memo(), now, now);
        return visit(id);
    }
    public Visit visit(UUID id) {
        return db.query("SELECT * FROM visit WHERE id=?", (r,n) -> visit(r), id)
                .stream().findFirst().orElseThrow(() -> new ApiException(404, "방문 기록을 찾지 못했어요."));
    }
    public Visit updateVisit(UUID id, VisitInput input) {
        if (db.update("UPDATE visit SET visited_on=?,memo=?,updated_at=? WHERE id=?", input.visitedOn(), input.memo(),
                OffsetDateTime.now(ZoneOffset.UTC), id) == 0) throw new ApiException(404, "방문 기록을 찾지 못했어요.");
        return visit(id);
    }
    public void deleteVisit(UUID id) {
        if (db.update("DELETE FROM visit WHERE id=?", id) == 0) throw new ApiException(404, "방문 기록을 찾지 못했어요.");
    }

    private static PublicPlace publicPlace(ResultSet r) throws SQLException {
        return new PublicPlace(r.getObject("id", UUID.class), Source.valueOf(r.getString("source")),
                r.getString("district_code"), r.getString("management_id"), r.getString("name"),
                r.getString("address"), r.getString("category"), r.getObject("latitude", Double.class),
                r.getObject("longitude", Double.class), BusinessStatus.valueOf(r.getString("business_status")),
                r.getString("source_updated_at"));
    }
    private static Restaurant restaurant(ResultSet r) throws SQLException {
        return new Restaurant(r.getObject("id", UUID.class), r.getString("origin"),
                r.getObject("public_place_id", UUID.class), r.getString("name"), r.getString("address"),
                r.getObject("latitude", Double.class), r.getObject("longitude", Double.class),
                r.getObject("created_at", OffsetDateTime.class));
    }
    private static Visit visit(ResultSet r) throws SQLException {
        return new Visit(r.getObject("id", UUID.class), r.getObject("restaurant_id", UUID.class),
                r.getObject("visited_on", java.time.LocalDate.class), r.getString("memo"),
                r.getObject("created_at", OffsetDateTime.class), r.getObject("updated_at", OffsetDateTime.class));
    }
}
