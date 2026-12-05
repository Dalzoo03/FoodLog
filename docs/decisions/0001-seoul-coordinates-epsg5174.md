# 0001 — Seoul LOCALDATA X/Y are EPSG:5174

- Date: 2026-12-05
- Status: Accepted

## Context
Seoul Open API datasets `LOCALDATA_072404` (일반음식점), `072405` (휴게음식점), `072218` (제과점) give planar `X`/`Y` (e.g. 파리바게트 양천향교점: X=185920.21, Y=451605.39), not WGS84. The app needs WGS84 latitude/longitude. The CRS is not stated in the API response, and the script that produced the earlier 1,700-row sample was not in the repo, so its conversion could not be reused or checked.

## Decision
Convert with `EPSG:5174` (Korean 1985 / Modified Central Belt, Bessel, with the EPSG datum shift) → `EPSG:4326` using pyproj (`tools/seoul_catalog.py`). Coordinates outside lat 37.3–37.8 / lon 126.6–127.3 are written as null.

## Alternatives considered
| CRS | Result for the 10 test places |
|---|---|
| **EPSG:5174** | median ≈ 9 m, 9 of 10 within 26 m, max 82 m |
| EPSG:2097 | ≈ 184–264 m off for every place |
| EPSG:5181, 5186, no datum shift | 파리바게트 point alone was 280 m to 100 km off; not pursued |
| Reuse the old sample's numbers | its 파리바게트 point was ≈ 28 m from the 5174 result and the method is unknown |

## Evidence
- Reference points: 10 currently operating bakeries from `LOCALDATA_072218` rows 1–300, each matched to a NAVER local-search result with the same road name + building number. NAVER coordinates were used only for this one-off comparison and were not stored anywhere (NAVER terms: search results are view-only).
- Per-place distance, 5174 vs NAVER: 25.7, 6.1, 12.8, 10.4, 1.4, 81.5, 6.5, 11.4, 1.3, 8.1 m.
- `docs/PUBLIC_PLACE_DATA_REVIEW.md` already notes the national standard dataset is published in EPSG:5174, consistent with this.
- End-to-end: the app pin for 파리바게트 양천향교점 lands at 강서로 462 next to 양천향교역 (live UI test screenshot, 2026-12-05).

## Consequences / open issues
- The 82 m outlier (오전오시) is likely source data or POI-vs-building difference; not investigated.
- Nationwide data (MOIS) must be checked the same way before trusting its CRS.
