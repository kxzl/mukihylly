"""Adds name_<code> and series_<code> to a catalog.json from the <code>.json files beside this script.

    python3 -I tools/catalog/i18n/apply_i18n.py catalog.json catalog-i18n.json

The codes are nb, fi and sv. Entries marked "unchanged" get no name_<code> (the app falls back to
English). Running it twice gives the same file: earlier name_<code> and series_<code> fields are
replaced. Prints one line per language: how many names were set, how many mugs have no row.
Exits 1 if a row names an id that is not in the catalog.

From Python: `from apply_i18n import apply; apply(catalog_dict)` returns the report lines.
"""
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).parent
CODES = ("nb", "fi", "sv")


def load(code, folder=HERE):
    return json.loads((folder / f"{code}.json").read_text(encoding="utf-8"))


def apply(catalog, folder=HERE, codes=CODES):
    """Merges the translations into `catalog` (a dict with "mugs"). Returns (report lines, ok)."""
    lines, ok = [], True
    ids = {m["id"] for m in catalog["mugs"]}
    for code in codes:
        data = load(code, folder)
        assert data["language"] == code, f"{code}.json says language {data['language']!r}"
        extra = sorted(set(data["mugs"]) - ids)
        missing, set_names = [], 0
        for mug in catalog["mugs"]:
            mug.pop(f"name_{code}", None)
            mug.pop(f"series_{code}", None)
            row = data["mugs"].get(mug["id"])
            if row is None:
                missing.append(mug["id"])
            elif row.get("name"):
                mug[f"name_{code}"] = row["name"]
                set_names += 1
            series = data["series"].get(mug.get("series"))
            if series:
                mug[f"series_{code}"] = series
        if extra:
            ok = False
        lines.append(f"{code}: {set_names} names set, {len(missing)} mugs without a row {missing}, "
                     f"{len(extra)} rows for unknown ids {extra}")
    return lines, ok


if __name__ == "__main__":
    src, dst = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    cat = json.loads(src.read_text(encoding="utf-8"))
    report, ok = apply(cat)
    dst.write_text(json.dumps(cat, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(cat['mugs'])} mugs")
    print("\n".join(report))
    sys.exit(0 if ok else 1)
