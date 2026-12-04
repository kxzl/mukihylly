"""Command line: `python3 -I -m muki <check|build|publish|new> ...` (run from tools/catalog)."""

from __future__ import annotations

import argparse
import datetime as dt
import sys
from pathlib import Path

from . import build as build_mod
from . import check as check_mod
from . import model, publish


def _print_report(rep: check_mod.Report) -> None:
    for w in rep.warnings:
        print(f"warning: {w}", file=sys.stderr)
    for e in rep.errors:
        print(f"error: {e}", file=sys.stderr)


def cmd_check(args, root: Path) -> int:
    rep = check_mod.run(root)
    _print_report(rep)
    if not rep.ok:
        print(f"FAILED: {len(rep.errors)} error(s)", file=sys.stderr)
        return 1
    ds = rep.dataset
    print(f"OK: {len(ds.mugs)} mug(s), {len(ds.series)} series, {len(rep.warnings)} warning(s)")
    return 0


def cmd_build(args, root: Path) -> int:
    try:
        if args.sample:
            data = build_mod.build_sample(root)
            out = Path(args.out) if args.out else root / "build" / "sample.json"
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(data)
            print(f"wrote {out} ({len(data)} bytes, invented sample data)")
            return 0
        res = build_mod.build(root, min_app=args.min_app)
    except build_mod.BuildError as exc:
        for e in exc.errors:
            print(f"error: {e}", file=sys.stderr)
        print(f"FAILED: {len(exc.errors)} error(s), nothing written", file=sys.stderr)
        return 1
    _print_report(res.report)
    out = build_mod.write_dist(root, res.files)
    total = sum(len(b) for b in res.files.values())
    print(f"built version {res.version} (updated {res.updated}) into {out}: {len(res.files)} files, {total} bytes")
    return 0


def cmd_publish(args, root: Path) -> int:
    if not args.dry_run:
        print("error: only `publish --dry-run` exists in phase 1. Nothing is deployed.", file=sys.stderr)
        return 2
    return publish.dry_run(root, sys.stdout)


def cmd_new(args, root: Path) -> int:
    try:
        series = model.load_series(root / model.SERIES_FILE)
        by_key = {s.key: s for s in series}
        if args.series not in by_key:
            print(f"error: series {args.series!r} not found. Have: {', '.join(by_key) or '(none)'}", file=sys.stderr)
            return 2
        mdir = root / model.MUGS_DIR
        existing = {p.stem for p in mdir.glob("*.yaml")} if mdir.is_dir() else set()
        mug_id = args.id or model.suggest_id(args.name, args.year, by_key[args.series], existing)
        if not model.ID_RE.match(mug_id):
            print(f"error: bad id {mug_id!r}: use a-z, 0-9 and single hyphens", file=sys.stderr)
            return 2
        path = mdir / f"{mug_id}.yaml"
        if mug_id in existing:
            print(f"error: {path} already exists. Ids are never reused.", file=sys.stderr)
            return 2
        mdir.mkdir(exist_ok=True)
        path.write_text(
            model.scaffold_yaml(mug_id, args.name, args.year, args.series, dt.date.today().isoformat()),
            encoding="utf-8",
        )
    except model.ModelError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(f"created {path}")
    print("next: fill edition, retired, volume_dl, source_note; edit the id/file name now if you want it shorter; then `muki check`")
    return 0


def parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="muki", description="Mukihylly catalog tool (phase 1: facts only)")
    ap.add_argument("--root", type=Path, default=model.DEFAULT_ROOT, help="catalog folder (default: tools/catalog)")
    sub = ap.add_subparsers(dest="cmd", required=True)

    sub.add_parser("check", help="validate schema and cross-file rules").set_defaults(fn=cmd_check)

    b = sub.add_parser("build", help="write dist/ (catalog, manifest, _headers)")
    b.add_argument("--sample", action="store_true", help="write the image-free sample from sample/ (invented names) instead")
    b.add_argument("--out", help="with --sample: output file (default build/sample.json)")
    b.add_argument("--min-app", default=build_mod.MIN_APP, help=f"manifest min_app (default {build_mod.MIN_APP})")
    b.set_defaults(fn=cmd_build)

    p = sub.add_parser("publish", help="diff dist/ against the live catalog")
    p.add_argument("--dry-run", action="store_true", help="required in phase 1: print the diff and the wrangler command")
    p.set_defaults(fn=cmd_publish)

    n = sub.add_parser("new", help="scaffold mugs/<id>.yaml with a suggested id")
    n.add_argument("name")
    n.add_argument("year", type=int)
    n.add_argument("--series", required=True, help="series key from series.yaml")
    n.add_argument("--id", help="use this id instead of the suggestion")
    n.set_defaults(fn=cmd_new)
    return ap


def main(argv: list[str] | None = None) -> int:
    args = parser().parse_args(argv)
    return args.fn(args, args.root.resolve())
