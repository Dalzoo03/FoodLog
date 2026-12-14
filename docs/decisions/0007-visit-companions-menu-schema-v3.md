# 0007 — Visit companions/menu (SwiftData V3), search→record flow, pin redesign

Date: 2026-12-15

- `Visit.companions` / `Visit.menu` (String, default "", trimmed, ≤200 chars) arrive in `FoodLogSchemaV3`
  with a lightweight V2→V3 stage. V1 and V2 used the same live `Visit` class, so adding fields would have
  changed their hashes too; the old shape is now frozen as `FoodLogSchemaV1.Visit` (shared by V1 and V2)
  so existing stores still match V2 and migrate. Covered by `testV2StoreMigratesToV3WithEmptyCompanionsAndMenu`.
- VisitEditor "음식점 검색" picks a public-data place and links it at once via
  `DiaryStore.restaurantFromPublic` (reuses same trimmed name + address, else creates). NAVER results are
  still never stored; "직접 등록하기" opens `RestaurantEditor` prefilled with the typed name after the search sheet closes.
- Location permission is requested once on first launch (map home `onAppear`, only while `.notDetermined`).
- Map pins are drawn once per style into `PinImageCache` (olive #263B25 visited, cream #FAF7F0 saved,
  selected = larger + halo), so rebuilding pins reuses bitmaps.
- Flyway V3 checksum: the file's comment changed after it was applied; both `foodlog` and `foodlog_test`
  indexes matched the file, so `flyway_schema_history.checksum` was set to 841596552 by hand.
