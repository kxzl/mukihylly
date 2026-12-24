"""Adds name_<code> and series_<code> to a catalog.json from the <code>.json files beside this script.

    python3 -I tools/catalog/i18n/apply_i18n.py catalog.json catalog-i18n.json

The codes are nb, fi and sv. Entries marked "unchanged" get no name_<code> (the app falls back to
English). Running it twice gives the same file: earlier name_<code> and series_<code> fields are
replaced. Prints one line per language: how many names were set, how many mugs have no row.
Exits 1 if a row names an id that is not in the catalog.

A joints.json beside the language files (or `--joints PATH`) adds `name_joints`: `{"joints": ["Sail|boat", ...]}`,
the good places to break long words, the best entry of a word first. Every mug with that word in a name gets the
entry. Exits 1 if an entry is no word of any name. With no such file the catalog's `name_joints` stay as they are.

The nine letter mugs that are on no checklist (ABC_LETTERS) are put in the series "ABC letter mugs".

From Python: `from apply_i18n import apply; apply(catalog_dict)` returns the report lines.
"""
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).parent
sys.path.insert(0, str(HERE.parent))
from muki import joints as joint_rule  # noqa: E402
CODES = ("nb", "fi", "sv")
# Letter mugs that are on no checklist: the assemble step files them under "Other cups" (published 9006 moved them).
ABC_LETTERS = tuple(f"o-abc-{letter}" for letter in ("a", "ae", "d", "f", "i", "n", "r", "s", "y"))
ABC_SERIES = "ABC letter mugs"


def load(code, folder=HERE):
    return json.loads((folder / f"{code}.json").read_text(encoding="utf-8"))


def apply_joints(catalog, entries, codes=CODES):
    """Sets `name_joints` on every mug from the word list `entries`. Returns (report line, ok)."""
    used, mugs = set(), 0
    for mug in catalog["mugs"]:
        mug.pop("name_joints", None)
        names = [mug[k] for k in ("name", *(f"name_{c}" for c in codes)) if mug.get(k)]
        own = [e for e in entries if joint_rule.problem(e, names) is None]
        if own:
            mug["name_joints"] = own
            used.update(own)
            mugs += 1
    unused = [e for e in entries if e not in used]
    return f"joints: {len(used)} entries on {mugs} mugs, {len(unused)} fit no name {unused}", not unused


def apply(catalog, folder=HERE, codes=CODES, joints=None):
    """Merges the translations into `catalog` (a dict with "mugs"). Returns (report lines, ok)."""
    lines, ok = [], True
    for mug in catalog["mugs"]:
        if mug["id"] in ABC_LETTERS:
            mug["series"] = ABC_SERIES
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
    joints = pathlib.Path(joints or folder / "joints.json")
    if joints.is_file():
        line, fits = apply_joints(catalog, json.loads(joints.read_text(encoding="utf-8"))["joints"])
        lines.append(line)
        ok = ok and fits
    return lines, ok


if __name__ == "__main__":
    args, joints = sys.argv[1:], None
    if "--joints" in args:
        at = args.index("--joints")
        joints = pathlib.Path(args[at + 1])
        if not joints.is_file():
            sys.exit(f"no such file: {joints}")
        del args[at : at + 2]
    src, dst = pathlib.Path(args[0]), pathlib.Path(args[1])
    cat = json.loads(src.read_text(encoding="utf-8"))
    report, ok = apply(cat, joints=joints)
    dst.write_text(json.dumps(cat, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(cat['mugs'])} mugs")
    print("\n".join(report))
    sys.exit(0 if ok else 1)
