"""Write the ECB euro reference rates into a catalog as `eur_rates`, before a publish.

    python3 -I rates.py CATALOG_JSON [--dry-run] [--xml FILE]

Fetches https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml (public, free, one request) and sets

    "eur_rates": {"NOK": 11.4837, "SEK": 11.0512, "updated": "2026-12-19"}

in CATALOG_JSON. The app uses these rates when they are present and sane, and its built-in fixed rates otherwise. The
sanity rule here matches the app: a rate must be positive and within 50 percent of the built-in one (NOK 11.6, SEK
11.2), else this script stops and writes nothing. If a `manifest.json` sits next to the catalog, its catalog `sha256`
(and `bytes`, when present) is updated too, so `publish.py` still accepts the folder. Standard library only.
It never publishes. `--dry-run` fetches and checks, prints what it would write, and changes nothing. `--xml FILE` reads a
saved copy instead of fetching.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

ECB_URL = "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml"
MAX_BYTES = 1_000_000
TIMEOUT = 20
# Must match the app: lib/models/eur_rates.dart.
BUILT_IN = {"NOK": 11.6, "SEK": 11.2}
TOLERANCE = 0.5
ECB_NS = "{http://www.ecb.int/vocabulary/2002-08-01/eurofxref}"


class RatesError(Exception):
    pass


def fetch(url: str = ECB_URL) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "mukihylly-rates/1"})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
        data = r.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise RatesError("ECB answer is unexpectedly large")
    return data


def parse_ecb(xml: bytes) -> dict:
    """The ECB daily XML to `{"NOK": ..., "SEK": ..., "updated": "YYYY-MM-DD"}`. Raises RatesError on anything odd."""
    try:
        root = ET.fromstring(xml)
    except ET.ParseError as e:
        raise RatesError(f"ECB answer is not valid XML: {e}") from e
    day = next((c for c in root.iter(f"{ECB_NS}Cube") if c.get("time")), None)
    if day is None:
        raise RatesError("ECB answer has no dated Cube")
    found = {c.get("currency"): c.get("rate") for c in day.iter(f"{ECB_NS}Cube") if c.get("currency")}
    out: dict = {}
    for code, base in BUILT_IN.items():
        raw = found.get(code)
        if raw is None:
            raise RatesError(f"ECB answer has no {code} rate")
        try:
            rate = float(raw)
        except ValueError as e:
            raise RatesError(f"{code} rate is not a number: {raw!r}") from e
        if not (rate == rate and base * (1 - TOLERANCE) < rate < base * (1 + TOLERANCE)):
            raise RatesError(f"{code} rate {rate} is outside 50% of the built-in {base}: not used")
        out[code] = round(rate, 4)
    out["updated"] = day.get("time")
    return out


def sha256(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def apply(catalog_path: Path, rates: dict, *, dry_run: bool = False) -> list[str]:
    """Sets `eur_rates` in the catalog and fixes the sibling manifest. Returns what was (or would be) done."""
    catalog_path = Path(catalog_path)
    catalog = json.loads(catalog_path.read_bytes())
    if not isinstance(catalog, dict) or not isinstance(catalog.get("mugs"), list):
        raise RatesError(f"{catalog_path} is not a catalog")
    old = catalog.get("eur_rates")
    catalog["eur_rates"] = rates
    lines = [f"eur_rates: {old!r} -> {rates!r}"]
    new_bytes = json.dumps(catalog, indent=1, ensure_ascii=False).encode()
    man_path = catalog_path.with_name("manifest.json")
    man = None
    if man_path.is_file():
        man = json.loads(man_path.read_bytes())
        entry = man.get("files", {}).get("catalog")
        if isinstance(entry, dict):
            entry["sha256"] = sha256(new_bytes)
            if "bytes" in entry:
                entry["bytes"] = len(new_bytes)
            lines.append(f"manifest.json: catalog sha256 now {entry['sha256'][:12]}")
        else:
            man = None
    if dry_run:
        return ["dry run, nothing written: " + lines[0], *lines[1:]]
    catalog_path.write_bytes(new_bytes)
    if man is not None:
        man_path.write_text(json.dumps(man))
    return lines


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Write the ECB euro rates into a catalog.json as eur_rates.")
    ap.add_argument("catalog", type=Path, help="catalog.json of the local build folder")
    ap.add_argument("--dry-run", action="store_true", help="fetch and check, print, write nothing")
    ap.add_argument("--xml", type=Path, help="read this saved ECB XML instead of fetching")
    a = ap.parse_args(argv)
    try:
        xml = a.xml.read_bytes() if a.xml else fetch()
        for line in apply(a.catalog, parse_ecb(xml), dry_run=a.dry_run):
            print(line)
    except (RatesError, OSError, json.JSONDecodeError) as e:
        print(f"rates: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
