#!/usr/bin/env python3
"""Build normalized FoodLog catalog files from Seoul Open API LOCALDATA datasets.

Fetches 일반음식점 / 휴게음식점 / 제과점영업, keeps currently operating rows
(TRDSTATEGBN == "01") plus rows closed on/after --closed-since (default: 3 years ago)
so a re-import flips places that closed since the last load to CLOSED. Converts X/Y (EPSG:5174, Korean 1985 modified central belt)
to WGS84, and writes chunks that satisfy the Spring importer contract
(crs EPSG:4326, <= 10,000 rows and < 10 MB per file).

Usage (pyproj required, e.g. in a venv):
    SEOUL_OPEN_API_KEY=... python tools/seoul_catalog.py --out catalog-local/seoul
Then:
    FOODLOG_CATALOG_FILE=./catalog-local/seoul ./mvnw spring-boot:run

The key is read from the environment only and never written or printed.
"""
import argparse
import datetime
import json
import math
import os
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from pyproj import Transformer

DATASETS = {
    "LOCALDATA_072404": "SEOUL_GENERAL",  # 일반음식점
    "LOCALDATA_072405": "SEOUL_REST",     # 휴게음식점
    "LOCALDATA_072218": "SEOUL_BAKERY",   # 제과점영업
}
PAGE = 1000  # Seoul Open API maximum rows per request
CHUNK = 10_000
TO_WGS84 = Transformer.from_crs("EPSG:5174", "EPSG:4326", always_xy=True)


def fetch_page(key: str, service: str, start: int, attempts: int = 4) -> dict:
    url = f"http://openapi.seoul.go.kr:8088/{urllib.parse.quote(key)}/json/{service}/{start}/{start + PAGE - 1}/"
    for attempt in range(attempts):
        try:
            with urllib.request.urlopen(url, timeout=60) as response:
                body = json.load(response)[service]
            if body.get("RESULT", {}).get("CODE") != "INFO-000":
                raise RuntimeError(body.get("RESULT"))
            return body
        except Exception as error:  # noqa: BLE001 - retried, then surfaced without the URL (contains key)
            if attempt == attempts - 1:
                raise RuntimeError(f"{service} rows {start}-{start + PAGE - 1} failed: {type(error).__name__}") from None
            time.sleep(2 ** attempt)
    raise AssertionError


def clean(value) -> str:
    return (value or "").strip()


STATUS = {"01": "OPEN", "03": "CLOSED"}  # anything else (휴업 등) -> OTHER


def normalize(row: dict, source: str, closed_since: str = "") -> dict | None:
    status = STATUS.get(clean(row.get("TRDSTATEGBN")), "OTHER")
    if status != "OPEN":
        closed_on = clean(row.get("DCBYMD")).replace("-", "")[:8]
        if not closed_since or not closed_on or closed_on < closed_since:
            return None
    name = clean(row.get("BPLCNM"))
    address = clean(row.get("RDNWHLADDR")) or clean(row.get("SITEWHLADDR"))
    district, management = clean(row.get("OPNSFTEAMCODE")), clean(row.get("MGTNO"))
    if not (name and address and district and management):
        return None
    latitude = longitude = None
    try:
        x, y = float(clean(row.get("X"))), float(clean(row.get("Y")))
        lon, lat = TO_WGS84.transform(x, y)
        # Keep only points that land in/near Seoul; anything else is a bad source coordinate.
        if math.isfinite(lat) and math.isfinite(lon) and 37.3 <= lat <= 37.8 and 126.6 <= lon <= 127.3:
            latitude, longitude = round(lat, 7), round(lon, 7)
    except ValueError:
        pass
    return {
        "source": source,
        "districtCode": district[:40],
        "managementId": management[:100],
        "name": name[:200],
        "address": address[:500],
        "category": clean(row.get("UPTAENM"))[:100],
        "latitude": latitude,
        "longitude": longitude,
        "businessStatus": status,
        "sourceUpdatedAt": (clean(row.get("UPDATEDT")) or clean(row.get("LASTMODTS")) or "unknown")[:40],
    }


def collect(key: str, service: str, source: str, workers: int, closed_since: str) -> list[dict]:
    total = int(fetch_page(key, service, 1)["list_total_count"])
    starts = range(1, total + 1, PAGE)
    places, done = [], 0
    with ThreadPoolExecutor(workers) as pool:
        for body in pool.map(lambda s: fetch_page(key, service, s), starts):
            places += [p for p in (normalize(r, source, closed_since) for r in body.get("row", [])) if p]
            done += 1
            print(f"\r{service}: {done}/{len(starts)} pages, {len(places)} kept", end="", file=sys.stderr)
    print(file=sys.stderr)
    return places


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="catalog-local/seoul")
    parser.add_argument("--workers", type=int, default=4)
    default_since = (datetime.date.today() - datetime.timedelta(days=3 * 365)).isoformat()
    parser.add_argument("--closed-since", default=default_since,
                        help="also import rows closed on/after this date (YYYY-MM-DD) as CLOSED; '' disables")
    args = parser.parse_args()
    key = os.environ.get("SEOUL_OPEN_API_KEY", "").strip()
    if not key:
        sys.exit("SEOUL_OPEN_API_KEY is not set")

    unique: dict[tuple, dict] = {}
    for service, source in DATASETS.items():
        for place in collect(key, service, source, args.workers, args.closed_since.replace("-", "")):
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
    with_coords = sum(p["latitude"] is not None for p in places)
    opened = sum(p["businessStatus"] == "OPEN" for p in places)
    print(f"wrote {len(places)} places ({opened} open, {len(places) - opened} closed since {args.closed_since}; "
          f"{with_coords} with coordinates) "
          f"in {math.ceil(len(places) / CHUNK)} files to {out}", file=sys.stderr)


if __name__ == "__main__":
    main()
