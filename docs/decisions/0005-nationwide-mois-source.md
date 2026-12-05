# 0005 — Nationwide catalog from the MOIS APIs; retire the Seoul source

- Date: 2026-12-05
- Status: Accepted
- Supersedes: 0003 (closure handling) for the catalog going forward

## Context
Seoul-only data (233,577 rows) misses every place outside Seoul. The project owner applied for the three 행정안전부 인허가 APIs on data.go.kr (일반음식점 15154916, 휴게음식점 15154921, 제과점영업 15155252) and put the key in `backend/.env` as `DATA_GO_KR_SERVICE_KEY`.

## Decision
1. `tools/mois_catalog.py` loads the three services as `MOIS_GENERAL` / `MOIS_REST` / `MOIS_BAKERY`.
2. **Full load = operating rows only** (`cond[SALS_STTS_CD::EQ]=01`).
3. **Updates = incremental** `--since <last load start>` using `cond[DAT_UPDT_PNT::GTE]`, all statuses, so a place that closed since the last load is upserted as `CLOSED`. This replaces 0003's "closed within 3 years" window.
4. **The Seoul source is retired.** MOIS already contains Seoul with the same management numbers, so keeping `SEOUL_*` rows would show every Seoul place twice. After the MOIS import, `SEOUL_*` rows not referenced by a saved restaurant are deleted, and `tools/seoul_catalog.py` is removed so it cannot be re-run by accident (it stays in git history, commit 6b6da38).
5. **Requests are split by local government** (`cond[OPN_ATMY_GRP_CD::EQ]`). The code list (230 codes on 2026-12-05) is collected from the bakery dataset, and the per-code totals must add up to the national totalCount, otherwise the tool warns.
6. Coordinates: `CRD_INFO_X/Y` → EPSG:5174 → WGS84, kept only inside lat 33.0–38.7 / lon 124.5–132.0 (mainland, Jeju, Ulleung, Dokdo).

## Alternatives considered
- Keep Seoul + MOIS and de-duplicate at query time: two pipelines and a merge rule for one dataset.
- Full load including closed rows: 2.3M+ closed rows across the three services for data nobody searches.
- Nationwide CSV download (file.localdata.go.kr): no key needed, but only 일반음식점 is documented there and change tracking would mean diffing whole files.

## Evidence (2026-12-05)
- Endpoint: `https://apis.data.go.kr/1741000/<service>/info` returned 200 with the key; other guessed paths returned `NO_OPENAPI_SERVICE_ERROR`. The dataset pages list no operation path or response fields; fields were read from a live response (`BPLC_NM`, `ROAD_NM_ADDR`, `LOTNO_ADDR`, `SALS_STTS_CD`, `CRD_INFO_X/Y`, `MNG_NO`, `OPN_ATMY_GRP_CD`, `DAT_UPDT_PNT`, …).
- Counts (totalCount): general 2,315,106 (open 672,118), rest 655,753 (open 198,654), bakeries 71,398 (open 20,437) → 891,209 operating places.
- `numOfRows` max is 100 (dataset page) → ≈ 8,920 requests for a full load.
- **Offset paging gets slow with depth** (general_restaurants, open only): page 1 5.9 s, page 300 27.6 s, pages 3,000 and 6,000 failed after 60 s. A first unsplit run reached only ~250 of 6,722 pages in 21 minutes and was stopped. Filtering by one district (`3220000`): page 1 in 1.6 s. Filtering by a license month instead: 6.1–6.6 s per page, so district split was chosen.
- Bakeries with the district split: 230 codes, per-code totals = national total (20,437), 3 min 28 s including code discovery.
- CRS: dataset page states "보정계수 안들어간 Bessel 중부원점TM(EPSG:5174)". Spot checks after conversion: 광주 서구청 (경열로 33) → 35.15205, 126.89001 (actual building ≈ 35.152, 126.890); a row with negative Y lands in 서귀포 (33.271, 126.277), which is expected south of the 38°N origin.
- Same source as Seoul: 파리바게트 양천향교점 has management number `3150000-121-2016-00017` and converts to exactly 37.5666239, 126.8414197 in both datasets.
- Data freshness: the page says the data is current as of two days before.

## Result (2026-12-05)
- Full load started 17:37:24, finished 18:48 (~71 min): 891,209 OPEN rows, 860,439 with coordinates (96.5%), 90 chunk files; per-district totals matched the national totals for all three services.
- Import into PostgreSQL: ~35 s. Then 233,577 `SEOUL_*` rows were deleted (none referenced by a saved restaurant).
- Checks: "해운대 돼지국밥" and "제주 고기국수" now return places outside Seoul; 파리바게트 양천향교점 is a single row (no duplicate).
- First full load start stamp for the next incremental run: `20261205173724`.

## Consequences / open issues
- Daily traffic limit for the development key is not on the dataset page; not yet known. A full load stays well under 10k requests per service.
- The incremental mode has not been exercised against a real later day yet.
- 2-character searches remain a sequential scan (see 0004); measure at ~890k rows.
