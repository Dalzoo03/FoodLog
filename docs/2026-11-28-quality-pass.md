# FoodLog quality pass

Scope: audit and repair the existing local-first app before any backend/AWS deployment. Retain the approved map-first flow and forest/sage design. No user-store reset, schema migration, server, account, photo or backup feature added. Branch begins at b6cb0bf; working tree was clean.

Inspect all app entry, persistence, candidate/notification, location, projection, editor and navigation paths plus build config and tests. Treat this as one user's diary with roughly 100 restaurants / 1,000 visits; include a larger projection benchmark to expose repeated work.

Work:
1. Establish baseline tests and performance. Add red regression checks for concrete audit findings before fixes.
2. Repair coordinate-versioned geofence reconciliation, notification outcome handling, original-timezone date presentation and foreground-location state as evidence warrants.
3. Stop repeated full-history aggregation during map state changes. Make exactly overlapping pins individually selectable through a native menu. Reduce oversized headers/technical coordinate input clutter and preserve large-text accessibility.
4. Re-run all unit/integration/UI checks, unsigned Release build, and actual simulator screenshots (map, menu/sheet, list, dark/large text). Review the final change independently.
5. Record measured results, fixed bugs and unverified device-only or missing v1 requirements. Do not claim deployment readiness from simulator checks.

Testing uses an identical temporary source copy if Desktop file coordination blocks Xcode. Existing data and sibling projects remain untouched. No GitHub push or AWS resource creation is part of this pass.
