# 0003 — Import places closed in the last 3 years as CLOSED

- Date: 2026-12-05
- Status: Accepted — superseded by 0005 (incremental updates)

## Context
The first Seoul load imported only operating rows. The importer upserts and never deletes, so a place imported as OPEN that later closed would stay OPEN forever.

## Decision
`tools/seoul_catalog.py` also imports rows with `TRDSTATEGBN=03` (폐업) whose closing date `DCBYMD` is on/after `--closed-since` (default: today − 3 years) as `CLOSED`. Any other non-operating state maps to `OTHER`. Search hides non-OPEN rows unless `includeClosed=true`.

## Alternatives considered
- Import all 545k+ closed rows: ~3× the table for data nobody searches.
- Delete rows missing from a new load: the source is per-dataset and partial loads would wipe valid places; deletion also breaks restaurants that reference a public place.
- Use `UPDATEDT` as the cutoff: rejected — a 2007 closure carried `UPDATEDT 2026-01-14` (bulk refresh), so it does not mean "recently changed".

## Evidence
- 3,000-row sample of `LOCALDATA_072404`: states seen were only `01 영업/정상` and `03 폐업`; every closed row had `DCBYMD`.
- Load on 2026-12-05: 161,499 OPEN + 72,078 CLOSED (since 2023-12-06) = 233,577 rows.
- Real check: "카페 더 스노우" (closed) is absent from default search and returned as CLOSED with `includeClosed=true`.

## Consequences
If the catalog is not reloaded for more than 3 years, closures in that gap are missed. Personal restaurant snapshots are never changed by a closure.
