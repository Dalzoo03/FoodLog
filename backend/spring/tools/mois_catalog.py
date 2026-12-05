#!/usr/bin/env python3
"""Build normalized FoodLog catalog files from the nationwide MOIS (행정안전부) APIs.

Datasets (data.go.kr, base https://apis.data.go.kr/1741000/<service>/info):
  general_restaurants -> MOIS_GENERAL (일반음식점)
  rest_cafes          -> MOIS_REST    (휴게음식점)
  bakeries            -> MOIS_BAKERY  (제과점영업)

Modes:
  full load    (default)        only operating rows (SALS_STTS_CD=01)
  incremental  --since STAMP    every row whose DAT_UPDT_PNT >= STAMP (YYYYMMDDHHMMSS),
                                any status, so closures since the last load become CLOSED

CRS: CRD_INFO_X/Y are EPSG:5174 per the dataset page (docs/decisions/0005).
Writes importer-sized chunks (crs EPSG:4326, <= 10,000 rows, < 10 MB).

Usage (pyproj required):
    DATA_GO_KR_SERVICE_KEY=... python tools/mois_catalog.py --out catalog-local/mois
    DATA_GO_KR_SERVICE_KEY=... python tools/mois_catalog.py --since 20261205000000 --out catalog-local/mois-delta
The key is read from the environment only and never written or printed.
"""
import argparse
import json
import math
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from pyproj import Transformer

SERVICES = {
    "general_restaurants": "MOIS_GENERAL",
    "rest_cafes": "MOIS_REST",
    "bakeries": "MOIS_BAKERY",
}
PAGE = 100  # documented maximum numOfRows
CHUNK = 10_000
STATUS = {"01": "OPEN", "03": "CLOSED"}  # anything else (휴업 등) -> OTHER
TO_WGS84 = Transformer.from_crs("EPSG:5174", "EPSG:4326", always_xy=True)


class ApiError(RuntimeError):
    pass


def fetch_page(key: str, service: str, page: int, filters: dict, attempts: int = 5) -> dict:
    query = {"serviceKey": key, "pageNo": page, "numOfRows": PAGE, "returnType": "json", **filters}
    url = f"https://apis.data.go.kr/1741000/{service}/info?" + urllib.parse.urlencode(query)
    for attempt in range(attempts):
        try:
            with urllib.request.urlopen(url, timeout=60) as response:
                payload = json.load(response)
            if "response" not in payload:  # gateway error envelope (quota, key, service)
                header = payload.get("OpenAPI_ServiceResponse", {}).get("cmmMsgHeader", {})
                raise ApiError(f"{header.get('errMsg')} / {header.get('returnAuthMsg')}")
            return payload["response"]["body"]
        except ApiError:
            raise
        except Exception as error:  # noqa: BLE001 - network/5xx: retry, never echo the URL (has key)
            if attempt == attempts - 1:
                raise RuntimeError(f"{service} page {page} failed: {type(error).__name__}") from None
            time.sleep(2 ** attempt)
    raise AssertionError


def clean(value) -> str:
    return (value or "").strip() if isinstance(value, str) else ""


def normalize(row: dict, source: str) -> dict | None:
    name = clean(row.get("BPLC_NM"))
    address = clean(row.get("ROAD_NM_ADDR")) or clean(row.get("LOTNO_ADDR"))
    district, management = clean(row.get("OPN_ATMY_GRP_CD")), clean(row.get("MNG_NO"))
    if not (name and address and district and management):
        return None
    latitude = longitude = None
    try:
        lon, lat = TO_WGS84.transform(float(clean(row.get("CRD_INFO_X"))), float(clean(row.get("CRD_INFO_Y"))))
        # Republic of Korea incl. Jeju, Ulleung and Dokdo; anything else is a bad source coordinate.
        if math.isfinite(lat) and math.isfinite(lon) and 33.0 <= lat <= 38.7 and 124.5 <= lon <= 132.0:
            latitude, longitude = round(lat, 7), round(lon, 7)
    except ValueError:
        pass
    return {
        "source": source,
        "districtCode": district[:40],
        "managementId": management[:100],
        "name": name[:200],
        "address": address[:500],
        "category": clean(row.get("BZSTAT_SE_NM"))[:100],
        "latitude": latitude,
        "longitude": longitude,
        "businessStatus": STATUS.get(clean(row.get("SALS_STTS_CD")), "OTHER"),
        "sourceUpdatedAt": (clean(row.get("DAT_UPDT_PNT")) or clean(row.get("LAST_MDFCN_PNT")) or "unknown")[:40],
    }


def total_count(key: str, service: str, filters: dict) -> int:
    return int(fetch_page(key, service, 1, filters).get("totalCount") or 0)


def district_codes(key: str, workers: int) -> list[str]:
    """Local-government codes seen in the (small, fast) bakery dataset, all statuses."""
    pages = range(1, math.ceil(total_count(key, "bakeries", {}) / PAGE) + 1)
    codes = set()
    with ThreadPoolExecutor(workers) as pool:
        for body in pool.map(lambda p: fetch_page(key, "bakeries", p, {}), pages):
            codes |= {clean(r.get("OPN_ATMY_GRP_CD")) for r in (body.get("items") or {}).get("item") or []}
    return sorted(c for c in codes if c)


def collect(key: str, service: str, source: str, filters: dict, workers: int, codes: list[str] | None) -> list[dict]:
    # The API pages by offset: page 300 took ~27 s and pages past ~3,000 timed out (60 s) on 2026-12-05.
    # Splitting by local government keeps every request on shallow pages (~1-2 s).
    total = total_count(key, service, filters)
    slices = [dict(filters)] if codes is None else [{**filters, "cond[OPN_ATMY_GRP_CD::EQ]": c} for c in codes]
    with ThreadPoolExecutor(workers) as pool:
        counts = list(pool.map(lambda f: total_count(key, service, f), slices))
    jobs = [(f, page) for f, n in zip(slices, counts) for page in range(1, math.ceil(n / PAGE) + 1)]
    if sum(counts) != total:
        print(f"warning: {service} district slices cover {sum(counts)} of {total} rows", file=sys.stderr)
    places, done = [], 0
    with ThreadPoolExecutor(workers) as pool:
        for body in pool.map(lambda job: fetch_page(key, service, job[1], job[0]), jobs):
            items = (body.get("items") or {}).get("item") or []
            places += [p for p in (normalize(r, source) for r in items) if p]
            done += 1
            if done % 200 == 0 or done == len(jobs):
                print(f"{service}: {done}/{len(jobs)} pages, {len(places)} kept", file=sys.stderr, flush=True)
    if len(places) < total * 0.95:
        print(f"warning: {service} kept {len(places)} of {total} rows", file=sys.stderr)
    return places


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="catalog-local/mois")
    parser.add_argument("--since", help="incremental: DAT_UPDT_PNT >= YYYYMMDDHHMMSS, all statuses")
    parser.add_argument("--service", choices=sorted(SERVICES), action="append",
                        help="limit to one or more services (default: all three)")
    parser.add_argument("--workers", type=int, default=8)
    args = parser.parse_args()
    key = os.environ.get("DATA_GO_KR_SERVICE_KEY", "").strip()
    if not key:
        sys.exit("DATA_GO_KR_SERVICE_KEY is not set")
    filters = {"cond[DAT_UPDT_PNT::GTE]": args.since} if args.since else {"cond[SALS_STTS_CD::EQ]": "01"}

    # Incremental loads are small enough to page directly; full loads are split by district.
    codes = None if args.since else district_codes(key, args.workers)
    if codes is not None:
        print(f"{len(codes)} district codes", file=sys.stderr, flush=True)
    unique: dict[tuple, dict] = {}
    for service in args.service or SERVICES:
        for place in collect(key, service, SERVICES[service], filters, args.workers, codes):
            unique[(place["source"], place["districtCode"], place["managementId"])] = place
    places = sorted(unique.values(), key=lambda p: (p["source"], p["districtCode"], p["managementId"]))

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("part-*.json"):
        old.unlink()
    for index in range(0, len(places), CHUNK):
        path = out / f"part-{index // CHUNK:03d}.json"
        path.write_text(json.dumps({"crs": "EPSG:4326", "places": places[index:index + CHUNK]}, ensure_ascii=False))
        assert path.stat().st_size < 10_000_000, path
    counts = {s: sum(p["businessStatus"] == s for p in places) for s in ("OPEN", "CLOSED", "OTHER")}
    with_coords = sum(p["latitude"] is not None for p in places)
    print(f"wrote {len(places)} places {counts} ({with_coords} with coordinates) "
          f"in {math.ceil(len(places) / CHUNK)} files to {out}", file=sys.stderr)


if __name__ == "__main__":
    main()
