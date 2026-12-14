# 0006 — Nearest-first public-place search (`lat`/`lon`) and the 2-char query path

Date: 2026-12-15

## Decision
- `GET /public-places` takes optional `lat`+`lon` (both or neither, WGS84 range; otherwise 400).
  With a location the server searches growing bounding boxes — 3 km → 15 km → 60 km → whole country —
  and stops at the first ring holding a full page (50). Each ring is a box (for the index) plus a circle
  check, so a box corner never outranks a nearer row just outside it. Rows are ordered by equirectangular
  distance; the response's `distanceMeters` is Haversine (mean Earth radius). Rows without coordinates
  come last in the country-wide step with `distanceMeters: null`.
- V3 adds one partial B-tree `public_place (latitude, longitude) WHERE business_status='OPEN' AND coords not null`.
- No extra name index (`lower(name) text_pattern_ops` etc.): measured on the real catalog, the 2-char
  no-location path is already ~75–90 ms as a parallel seq scan + top-N sort with
  `plan_cache_mode=force_custom_plan` (0004), so a new index would only slow imports.
- `--foodlog.allow-lan=true` (default false) lets `192.168.x.x`, `10.x.x.x` and `*.local` Host headers
  through `LocalRequestFilter` for device QA; also needs `--server.address=0.0.0.0`.

## Evidence (891,548 rows, local `foodlog-postgres`, warm cache, median of 5 curl runs)
| q | no location | lat=37.5445, lon=127.0560 |
|---|---|---|
| 성수 | 86 ms | 10 ms |
| 카페 | 90 ms | 10 ms |
| 국밥 | 73 ms | 33 ms |
| 스타벅스 | 10 ms | 7 ms |
| 없는가게이름 (country-wide fallback) | – | 12 ms |

The "15 s timeout" could not be reproduced on this DB before the change either (same ~80 ms), so the
no-location query was left as is; it was likely a cold cache or the pre-0004 generic plan.
