# 0002 — Rank name matches before address-only matches

- Date: 2026-12-05
- Status: Accepted

## Context
`/public-places` returns at most 50 rows. Ordered by name only, "성수" returned `(주) 뚝섬역가장맛있는족발` first (an address match in 성수동), and "카페" started with `(주)…` company names, so the place the user meant was often cut off.

## Decision
Order matches by: number of query tokens found in the **name** (desc) → name starts with the first token → shorter name → name, address, id. Every token must still appear in name or address (filter unchanged).

## Alternatives considered
- Name-only search: would drop legitimate "지역 + 음식" searches like "성수 파스타" where the area is only in the address.
- Full-text relevance (ts_rank / external search engine): no Korean tokenizer set up; overkill at this size.

## Evidence
- After the change: "성수" → 성수골 / 성수라 / 성수미…; "스타벅스 은평" → 스타벅스은평이마트점 / 스타벅스 은평구청입구점…
- Cost on 233k Seoul rows (H2, same DB file, 3rd warm round): 31 ms → 32 ms per query.
- Unit test `nameMatchesRankBeforeAddressOnlyMatches`.

## Consequences
No distance or popularity signal; a nearby branch is not preferred. Can be added later if the app sends a location.
