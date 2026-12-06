package com.foodlog.backend;

import static com.foodlog.backend.ApiModels.*;
import static org.junit.jupiter.api.Assertions.*;
import java.util.List;
import java.util.Map;
import java.time.LocalDate;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.ObjectMapper;

@SpringBootTest(properties = {"spring.datasource.url=jdbc:postgresql://127.0.0.1:5432/foodlog_test", "foodlog.catalog-file="})
class PlaceStoreTests {
    @Autowired PlaceStore store;
    @Autowired JdbcTemplate db;
    @Autowired ObjectMapper json;
    @BeforeEach void clear() {
        db.update("DELETE FROM visit"); db.update("DELETE FROM restaurant"); db.update("DELETE FROM public_place");
    }
    private PublicPlaceInput row(String name, BusinessStatus status) {
        return new PublicPlaceInput(Source.SEOUL_GENERAL, "test-district", "test-id", name,
                "테스트구 예제길 1", "한식", 37.5, 127.0, status, "2026-12-03");
    }
    @Test void reimportPreservesSavedSnapshotAndStableSourceId() {
        store.importCatalog(new CatalogFile("EPSG:4326", List.of(row("처음 식당", BusinessStatus.OPEN))));
        var source = store.search("테스트구 처음", false).getFirst();
        var saved = store.savePublic(source.id());
        assertEquals(saved.id(), store.savePublic(source.id()).id());
        store.importCatalog(new CatalogFile("EPSG:4326", List.of(row("바뀐 식당", BusinessStatus.CLOSED))));
        assertEquals(source.id(), store.search("바뀐", true).getFirst().id());
        assertTrue(store.search("바뀐", false).isEmpty());
        assertEquals("처음 식당", store.restaurant(saved.id()).name());
    }
    @Test void reimportWithoutCoordinatesKeepsKnownCoordinates() {
        store.importCatalog(new CatalogFile("EPSG:4326", List.of(row("좌표 식당", BusinessStatus.OPEN))));
        store.importCatalog(new CatalogFile("EPSG:4326", List.of(new PublicPlaceInput(Source.SEOUL_GENERAL,
                "test-district", "test-id", "좌표 식당", "테스트구 예제길 1", "한식", null, null, BusinessStatus.CLOSED, "2026-12-06"))));
        var place = store.search("좌표 식당", true).getFirst();
        assertEquals(37.5, place.latitude()); assertEquals(127.0, place.longitude());
        assertEquals(BusinessStatus.CLOSED.name(), String.valueOf(place.businessStatus()));
    }
    @Test void invalidCoordinatesRollBackWholeImport() {
        var bad = new PublicPlaceInput(Source.SEOUL_REST, "test", "bad", "잘못된 위치", "주소", "",
                200000.0, 450000.0, BusinessStatus.OPEN, "2026-12-03");
        assertThrows(ApiException.class, () -> store.importCatalog(new CatalogFile("EPSG:4326",
                List.of(row("첫 식당", BusinessStatus.OPEN), bad))));
        assertTrue(store.search("식당", true).isEmpty());
    }
    @Test void directoryImportLoadsEveryChunkAndSearchIgnoresCase(@org.junit.jupiter.api.io.TempDir java.nio.file.Path dir,
                                                                 @Autowired jakarta.validation.Validator validator) throws Exception {
        for (var part : List.of("part-000", "part-001")) {
            var place = new PublicPlaceInput(Source.SEOUL_BAKERY, "d", part, "Cafe " + part, "서울 테스트로 1", "", null, null,
                    BusinessStatus.OPEN, "2026-12-05");
            java.nio.file.Files.writeString(dir.resolve(part + ".json"),
                    json.writeValueAsString(new CatalogFile("EPSG:4326", List.of(place))));
        }
        java.nio.file.Files.writeString(dir.resolve("notes.txt"), "ignored");
        new CatalogImporter(dir.toString(), json, validator, store).run(null);
        assertEquals(2, store.search("CAFE 테스트로", false).size());
    }
    @Test void directoryImportRollsBackEarlierChunksWhenLaterChunkFails(@org.junit.jupiter.api.io.TempDir java.nio.file.Path dir,
                                                                       @Autowired jakarta.validation.Validator validator) throws Exception {
        java.nio.file.Files.writeString(dir.resolve("part-000.json"), json.writeValueAsString(new CatalogFile("EPSG:4326",
                List.of(row("롤백 첫청크", BusinessStatus.OPEN)))));
        var bad = new PublicPlaceInput(Source.SEOUL_REST, "d", "bad", "롤백 둘째", "주소", "", 200000.0, 450000.0,
                BusinessStatus.OPEN, "2026-12-05");
        java.nio.file.Files.writeString(dir.resolve("part-001.json"), json.writeValueAsString(new CatalogFile("EPSG:4326", List.of(bad))));
        var e = assertThrows(IllegalStateException.class, () -> new CatalogImporter(dir.toString(), json, validator, store).run(null));
        assertFalse(e.getMessage().contains(dir.toString()));
        assertTrue(store.search("롤백", true).isEmpty());

        // A Bean Validation failure in chunk #2 names the chunk and field path, and also imports nothing.
        java.nio.file.Files.writeString(dir.resolve("part-001.json"), json.writeValueAsString(new CatalogFile("EPSG:4326",
                List.of(new PublicPlaceInput(Source.SEOUL_REST, "d", "x", "", "주소", "", null, null, BusinessStatus.OPEN, "x")))));
        e = assertThrows(IllegalStateException.class, () -> new CatalogImporter(dir.toString(), json, validator, store).run(null));
        assertTrue(e.getMessage().contains("chunk #2"), e.getMessage());
        assertTrue(e.getMessage().contains("places[0].name"), e.getMessage());
        assertTrue(store.search("롤백", true).isEmpty());
    }
    @Test void nameMatchesRankBeforeAddressOnlyMatches() {
        store.importCatalog(new CatalogFile("EPSG:4326", List.of(
                new PublicPlaceInput(Source.SEOUL_GENERAL, "d", "a", "(주) 가나다 식당", "서울 성동구 성수동 1", "", null, null, BusinessStatus.OPEN, "x"),
                new PublicPlaceInput(Source.SEOUL_GENERAL, "d", "b", "성수 파스타 본점", "서울 성동구 아차산로 2", "", null, null, BusinessStatus.OPEN, "x"),
                new PublicPlaceInput(Source.SEOUL_GENERAL, "d", "c", "성수", "서울 성동구 왕십리로 3", "", null, null, BusinessStatus.OPEN, "x"))));
        assertEquals(List.of("성수", "성수 파스타 본점", "(주) 가나다 식당"),
                store.search("성수", false).stream().map(PublicPlace::name).toList());
        assertEquals("성수 파스타 본점", store.search("성수 파스타", false).getFirst().name());
    }
    @Test void unknownSelectionFieldsAreRejected() {
        assertThrows(Exception.class, () -> json.readValue(
                "{\"publicPlaceId\":\"00000000-0000-0000-0000-000000000001\",\"name\":\"외부 결과\"}", PublicSelection.class));
    }
    @Test void visitsMustBeDeletedBeforeRestaurant() {
        var saved = store.saveManual(new ManualRestaurant("내 식당", "", null, null));
        var visit = store.createVisit(saved.id(), new VisitInput(LocalDate.of(2026, 12, 3), "내 리뷰"));
        var conflict = assertThrows(ApiException.class, () -> store.deleteRestaurant(saved.id()));
        assertEquals(409, conflict.status());
        assertEquals("수정한 리뷰", store.updateVisit(visit.id(), new VisitInput(visit.visitedOn(), "수정한 리뷰")).memo());
        store.deleteVisit(visit.id()); store.deleteRestaurant(saved.id());
        assertTrue(store.restaurants(0).isEmpty());
    }
    @Test void futureVisitDateIsRejected(@Autowired jakarta.validation.Validator validator) {
        // Matches the iOS DiaryStore policy: a visit cannot be dated in the future.
        assertFalse(validator.validate(new VisitInput(LocalDate.of(2099, 1, 1), "미래")).isEmpty());
        assertTrue(validator.validate(new VisitInput(LocalDate.now(), "오늘")).isEmpty());
    }
    @Test void halfCoordinateCannotBeSaved() {
        assertThrows(ApiException.class, () -> store.saveManual(new ManualRestaurant("식당", "", 37.5, null)));
    }
    @Test void naverResponseNormalizesWithoutPersistence() {
        var places = NaverSearchService.normalize(Map.of("items", List.of(Map.of(
                "title", "<b>테스트</b> &amp; 식당", "roadAddress", "예제길", "category", "한식",
                "mapx", "1269730000", "mapy", "375796000", "link", "javascript:alert(1)"))));
        assertEquals("테스트 & 식당", places.getFirst().name());
        assertEquals(37.5796, places.getFirst().latitude(), 0.000001);
        assertEquals("", places.getFirst().link());
        assertTrue(store.restaurants(0).isEmpty());
        assertTrue(store.search("테스트", true).isEmpty());
    }
}
