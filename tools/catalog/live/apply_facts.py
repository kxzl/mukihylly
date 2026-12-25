"""Applies the checked corrections in facts.json to the hand-kept catalog.json.

    python3 -I tools/catalog/live/apply_facts.py SRC/catalog.json [--dry-run]

Each entry names a mug id, the value each field had (`was`) and the value it should have (`set`); null means the
field is absent. It writes nothing if a mug is missing or a field holds neither value: somebody changed the catalog
after the fact was checked. Ids are never changed. Running it twice changes nothing. Run apply_i18n.py after it (the
series names in other languages follow `series`), then finish.py (manifest.json holds the sha256 of catalog.json).
"""
import json
import pathlib
import sys

FACTS = pathlib.Path(__file__).with_name("facts.json")
FIELDS = ("name", "year", "retired", "size_l", "series", "edition", "season", "aliases")


def apply(catalog, facts):
    """Changes `catalog` in place. Returns (changed fields as text, problems); with problems nothing is changed."""
    mugs = {m["id"]: m for m in catalog["mugs"]}
    changes, problems = [], []
    for mug_id, fact in facts.items():
        mug = mugs.get(mug_id)
        if mug is None:
            problems.append(f"{mug_id}: not in the catalog")
            continue
        for field, value in fact["set"].items():
            now = mug.get(field)
            if field not in FIELDS:
                problems.append(f"{mug_id}: {field} is not a field facts may change")
            elif now == value:
                continue
            elif now != fact["was"].get(field):
                problems.append(f"{mug_id}: {field} is {now!r}, expected {fact['was'].get(field)!r}")
            else:
                changes.append((mug, field, value))
    if problems:
        return [], problems
    lines = []
    for mug, field, value in changes:
        lines.append(f"{mug['id']}: {field} {mug.get(field)!r} -> {value!r}")
        if value is None:
            mug.pop(field, None)
        else:
            mug[field] = value
    return lines, []


def main(argv):
    args = [a for a in argv if a != "--dry-run"]
    if len(args) != 1:
        print(__doc__)
        return 2
    path = pathlib.Path(args[0])
    catalog = json.loads(path.read_text(encoding="utf-8"))
    lines, problems = apply(catalog, json.loads(FACTS.read_text(encoding="utf-8"))["mugs"])
    for line in problems or lines:
        print(line)
    if problems:
        return 1
    print(f"{len(lines)} fields changed" + (" (dry run, nothing written)" if "--dry-run" in argv else ""))
    if lines and "--dry-run" not in argv:
        path.write_text(json.dumps(catalog, ensure_ascii=False, indent=1), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
