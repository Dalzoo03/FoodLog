# 0004 — Move the backend DB from H2 to PostgreSQL + pg_trgm

- Date: 2026-12-05
- Status: Accepted (approved by the project owner on 2026-12-05)

## Context
Nationwide restaurant/cafe/bakery data is expected to be ~2M rows (≈ 9× Seoul). Search is substring `LIKE '%token%'` over name + address in Korean. H2 has no index for that, so every query scans the table; server sync of personal records is also planned later and needs a real server DB.

## Decision
- PostgreSQL 17.6 in Docker (`backend/spring/compose.yaml`, bound to 127.0.0.1:5432), database created with `en_US.UTF-8` locale.
- `pg_trgm` GIN index on a stored generated column `search_text = lower(name || ' ' || address)`.
- Upserts use `INSERT … ON CONFLICT (id) DO UPDATE` sent as one JDBC batch per file chunk (`reWriteBatchedInserts=true`).
- Tests run against a separate `foodlog_test` database in the same container.
- The H2 file DB is retired; `V2` migration was rewritten for PostgreSQL (H2 history not carried over — it held only re-importable catalog data and no app data, the app keeps records in SwiftData).

## Alternatives considered
| Option | Why not |
|---|---|
| Stay on H2 + full scan | 31 ms at 233k in-DB; scales linearly → ~250 ms+ at 2M, every query |
| H2 + hand-built bigram table | tens of millions of rows to maintain; reinventing an index |
| Elasticsearch/OpenSearch + nori | extra service and sync pipeline for one search box |
| SQLite FTS5 | no substring match without trigram tokenizer setup; no server-sync story |
| `pg_bigm` (2-gram) | better for 2-char Korean queries but not in the official image; revisit if needed |

## Evidence (2026-12-05, Seoul data 233,577 rows, Mac under load avg ≈ 10)
- Locale check: `show_trgm('성수동 파스타')` returns 8 trigrams, i.e. Hangul is indexed (the C locale would drop it).
- `EXPLAIN ANALYZE … like '%스타벅스%' and like '%은평%'`: Bitmap Index Scan on `public_place_search_trgm`, **1.4 ms**.
- `… like '%성수%'` (2 characters): Parallel Seq Scan, **23.6 ms** — trigram indexes cannot serve tokens shorter than 3 characters.
- HTTP `/public-places` (java -jar, warm): 3+ char queries 3–9 ms; 2-char queries ("성수", "카페", "김밥") ≈ 29 ms. Same queries on H2 were ≈ 160 ms (jar) / ≈ 360 ms (`spring-boot:run`).
- Import of 233,577 rows into an empty table: ≈ 10 s (row-by-row upserts on PostgreSQL: ≈ 2–3 min).
- Backend tests: 9/9 pass on PostgreSQL.

## Consequences / open issues
- **2-character queries stay a sequential scan**: expected ≈ 200 ms at 2M rows. If that is too slow, options are `pg_bigm`, or a prefix index on `lower(name)`. Measure after the nationwide load before choosing.
- Running the backend now needs `docker compose up -d` in `backend/spring`.
- `spring-boot:run` adds `-XX:TieredStopAtLevel=1`; measure with `java -jar`.
- The server answers `/health` before the catalog import finishes (`ApplicationRunner` runs after startup); during import, search sees partial data.
