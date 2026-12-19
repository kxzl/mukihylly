"""Adds name_nb and series_nb to a catalog.json from nb.json.

    python3 tools/catalog/i18n/apply_nb.py catalog.json catalog-nb.json

Entries marked "unchanged" get no name_nb (the app falls back to English).
Prints what it did and any mug that has no row in nb.json.
"""
import json
import pathlib
import sys

here = pathlib.Path(__file__).parent
nb = json.loads((here / "nb.json").read_text(encoding="utf-8"))
catalog = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
missing = []
for mug in catalog["mugs"]:
    row = nb["mugs"].get(mug["id"])
    if row is None:
        missing.append(mug["id"])
    elif row.get("name"):
        mug["name_nb"] = row["name"]
    series = nb["series"].get(mug.get("series"))
    if series:
        mug["series_nb"] = series
pathlib.Path(sys.argv[2]).write_text(
    json.dumps(catalog, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
)
print(f"{len(catalog['mugs'])} mugs, {len(missing)} without a row: {missing}")
