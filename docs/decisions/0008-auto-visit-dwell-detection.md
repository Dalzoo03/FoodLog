# 0008 — Auto visit detection, step 1: CLVisit stays + /public-places/nearby

Date: 2026-12-15

- **Mechanism:** opt-in `startMonitoringVisits()` (needs Always permission). Region geofences remain for the one
  saved place; CLVisit covers any restaurant without the 20-region cap. Prompts come after the stay ends.
- **DwellPolicy (pure, unit tested):** reject `distantPast`/`distantFuture`, duration outside 20 min–4 h,
  accuracy outside (0, 150] m, points inside an IgnoredZone, and the same stay re-delivered
  (<10 min apart and <100 m). Search radius = clamp(accuracy, 50, 120) m.
- **Notifications:** 08–22 h, at most 3 per local day shared with region alerts.
- **Matching:** `GET /public-places/nearby?lat&lon&radiusMeters(30–500, default 100)&limit(1–30, default 10)`:
  V3 index bounding box → exact Haversine cut → nearest first. On the 891,548-row DB around 성수 (37.5445, 127.0560):
  5–10 ms for 100–500 m. The app asks for the top 5 and also lists saved places inside the radius (works offline).
  Multi-floor buildings get a list, never an automatic pick.
- **Storage:** SwiftData V4 adds `DwellEvent` (raw stay, device only) and `IgnoredZone` (≥150 m). NAVER is not used.
- **Not done yet:** real-device measurement of CLVisit delay and accuracy; learning frequent places automatically.
