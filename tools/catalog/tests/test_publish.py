import io
import json

from muki import build, cli, publish

from conftest import TODAY, mug_catalog, write_mug, write_published


def built(root):
    res = build.build(root, today=TODAY)
    build.write_dist(root, res.files)


def run_dry(root):
    out = io.StringIO()
    code = publish.dry_run(root, out)
    return code, out.getvalue()


def test_dry_run_first_publish_lists_everything_added_and_the_command(root):
    built(root)
    code, text = run_dry(root)
    assert code == 0
    assert text.count("  added ") == 3
    assert "version 0 -> 1" in text
    assert "npx wrangler pages deploy dist --project-name mukihylly-catalog" in text
    assert "catalog.mukihylly.app" in text
    assert "Files: 3," in text


def test_dry_run_diff_added_changed_removed_merged(root):
    old = {
        "mugs": [
            {"id": "vd-1994-lamplight", "name": "Lamplight Porch", "introduced": 1990},  # changed
            {"id": "wl-2016-snowlantern", "name": "Snow Lantern"},
            {"id": "vd-1994-old-dup", "name": "Dup"},  # merged now
        ],
        "replaced": {},
    }
    write_published(root, old, version=7)
    write_mug(root, "vd-1994-old-dup", replaced_by="vd-1994-lamplight")
    built(root)
    code, text = run_dry(root)
    assert code == 0, text
    assert "version 7 -> 8" in text
    assert "added    sb-2008-lighthouse-blue" in text
    assert "changed  vd-1994-lamplight" in text and "introduced" in text
    assert "merged   vd-1994-old-dup -> vd-1994-lamplight" in text
    assert "REMOVED" not in text


def test_diff_detects_plain_removal():
    d = publish.diff_catalogs(mug_catalog("a", "b"), {"mugs": [{"id": "a", "name": "a"}], "replaced": {}})
    assert d.removed == ["b"] and not d.added and not d.changed


def test_dry_run_needs_a_build(root):
    code, text = run_dry(root)
    assert code == 1 and "run `muki build`" in text


def test_dry_run_detects_stale_or_damaged_dist(root):
    built(root)
    write_published(root, mug_catalog("vd-1994-lamplight"), version=5)
    code, text = run_dry(root)
    assert code == 1 and "version 1 but the live version is 5" in text
    (root / "published" / "manifest.json").unlink()
    (root / "published" / "catalog.json").unlink()
    (root / "dist" / "catalog.v1.json").write_text("{}")
    code, text = run_dry(root)
    assert code == 1 and "damaged" in text


def test_dry_run_writes_nothing_outside_stdout(root):
    built(root)
    before = sorted(p.relative_to(root).as_posix() for p in root.rglob("*"))
    run_dry(root)
    assert before == sorted(p.relative_to(root).as_posix() for p in root.rglob("*"))
    assert not (root / "published").exists()


def test_real_publish_is_refused(root, capsys):
    built(root)
    assert cli.main(["--root", str(root), "publish"]) == 2
    assert "dry-run" in capsys.readouterr().err
