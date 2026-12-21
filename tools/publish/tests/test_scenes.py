import json
import sys
from pathlib import Path

import pytest
from conftest import make_pack, run, write_local

import publish as P

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scenes"))
import build_pack as B  # noqa: E402


def block(sid, dark=False):
    sfx = "-dark" if dark else ""
    return {
        "sky": f"{sid}/sky-tall{sfx}.webp",
        "strips": [{"file": f"{sid}/strip-1{sfx}.webp", "shadow": f"{sid}/shadow-1.webp", "y": 0.1, "x": 0, "w": 1}],
        "front": 0,
    }


def write_assets(d: Path, ids=("pencil-test-a", "pencil-test-b"), tag="a") -> Path:
    """An assets/scenes style folder: scenes.json plus the files each scene names."""
    listed = []
    for sid in ids:
        listed.append({"id": sid, "title": sid.title(), "style": "pencil", "header": f"{sid}/header.webp",
                       "diorama": block(sid), "diorama_dark": block(sid, dark=True)})
        for name in B.files_of(listed[-1]) + [f"{sid}/header.webp"]:
            (d / name).parent.mkdir(parents=True, exist_ok=True)
            (d / name).write_bytes(f"{name}-{tag}".encode() * 20)
    (d / "scenes.json").write_text(json.dumps(listed))
    return d


def manifest(host):
    return json.loads(host.store.get("manifest.json"))


@pytest.fixture
def assets(tmp_path):
    return write_assets(tmp_path / "assets")


def build_into(local, assets, *ids):
    assert B.main(["--assets", str(assets), "--ids", ",".join(ids), "--out", str(local)]) == 0
    return (local / "scenes.pack").read_bytes()


def test_builder_writes_an_index_first_and_only_the_named_files(assets, local, tmp_path):
    pack = build_into(local, assets, "pencil-test-b")
    names = [e["name"] for e in P.read_pack_names(pack)]
    assert names[0] == "scenes-pack.json"
    assert set(names[1:]) == {
        "pencil-test-b/sky-tall.webp", "pencil-test-b/strip-1.webp", "pencil-test-b/shadow-1.webp",
        "pencil-test-b/sky-tall-dark.webp", "pencil-test-b/strip-1-dark.webp",
    }
    index = json.loads((local / "scenes-pack.json").read_text())
    assert [s["id"] for s in index["scenes"]] == ["pencil-test-b"]
    assert "header" not in index["scenes"][0]
    assert P.check_scene_pack(pack) == ["pencil-test-b"]
    # Deterministic: the same input gives the same bytes.
    assert build_into(local, assets, "pencil-test-b") == pack
    B.main(["--assets", str(assets), "--all", "--out", str(local), "--extract", str(tmp_path / "x")])
    assert (tmp_path / "x/pencil-test-a/sky-tall.webp").read_bytes() == (assets / "pencil-test-a/sky-tall.webp").read_bytes()
    assert (tmp_path / "x/scenes-pack.json").is_file()


def test_builder_refuses_an_unknown_id_or_a_missing_file(assets, local):
    assert B.main(["--assets", str(assets), "--ids", "pencil-nope", "--out", str(local)]) == 1
    (assets / "pencil-test-a/strip-1.webp").unlink()
    assert B.main(["--assets", str(assets), "--ids", "pencil-test-a", "--out", str(local)]) == 1
    assert not (local / "scenes.pack").exists()


def test_scene_pack_becomes_an_immutable_versioned_manifest_entry(host, local, assets):
    pack = build_into(local, assets, "pencil-test-a", "pencil-test-b")
    rc, _ = run(host, "publish", "--src", str(local))
    assert rc == 0
    f = manifest(host)["files"]["scenes"]
    assert f == {"url": f"scenes.{P.sha256(pack)[:12]}.pack", "sha256": P.sha256(pack), "bytes": len(pack), "version": 1}
    assert host.store.get(f["url"]) == pack
    assert P.kind_of(f["url"]) == (P.BIN, P.CACHE_FOREVER)
    assert json.loads(host.store.get("releases/v9003.json"))["content"]["scenes"] == P.sha256(pack)


def test_no_scene_pack_means_no_entry(host, local):
    run(host, "publish", "--src", str(local))
    assert "scenes" not in manifest(host)["files"]


def test_a_publish_without_the_pack_keeps_the_live_one_and_its_version(host, local, assets):
    pack = build_into(local, assets, "pencil-test-a")
    run(host, "publish", "--src", str(local))
    (local / "scenes.pack").unlink()
    write_local(local, tag="b")
    run(host, "publish", "--src", str(local))
    f = manifest(host)["files"]["scenes"]
    assert manifest(host)["version"] == 9004 and f["sha256"] == P.sha256(pack) and f["version"] == 1


def test_a_new_pack_alone_publishes_with_a_higher_pack_version(host, local, assets):
    build_into(local, assets, "pencil-test-a")
    run(host, "publish", "--src", str(local))
    rc, lines = run(host, "publish", "--src", str(local))
    assert any("nothing changed" in x for x in lines)
    build_into(local, assets, "pencil-test-a", "pencil-test-b")
    run(host, "publish", "--src", str(local))
    m = manifest(host)
    assert m["version"] == 9004 and m["files"]["scenes"]["version"] == 2


def test_rollback_carries_the_live_pack(host, local, assets):
    build_into(local, assets, "pencil-test-a")
    run(host, "publish", "--src", str(local))
    write_local(local, tag="b")
    build_into(local, assets, "pencil-test-a", "pencil-test-b")
    run(host, "publish", "--src", str(local))
    now = manifest(host)["files"]["scenes"]
    run(host, "rollback")
    m = manifest(host)
    assert m["version"] == 9005 and m["files"]["scenes"] == now


def test_old_pack_object_is_pruned_when_no_release_keeps_it(host, local, assets):
    build_into(local, assets, "pencil-test-a")
    run(host, "publish", "--src", str(local))
    first = manifest(host)["files"]["scenes"]["url"]
    build_into(local, assets, "pencil-test-a", "pencil-test-b")
    run(host, "publish", "--src", str(local))
    assert host.store.size(first)
    P.prune(host, keep=1, log=lambda *_: None)
    assert host.store.size(first) is None
    assert host.store.size(manifest(host)["files"]["scenes"]["url"])


def _index(scenes):
    return json.dumps({"schema": 1, "scenes": scenes}).encode()


GOOD = {"id": "pencil-x", "title": "X", "style": "pencil", "diorama": block("pencil-x"),
        "diorama_dark": block("pencil-x", dark=True)}
GOOD_FILES = {n: b"x" for n in B.files_of(GOOD)}


@pytest.mark.parametrize("bad", [
    b"not a pack",
    make_pack({"pencil-x/sky-tall.webp": b"x"}),  # no index
    make_pack({"scenes-pack.json": b"{"}),
    make_pack({"scenes-pack.json": _index([])}),
    make_pack({"scenes-pack.json": _index([{**GOOD, "style": "oil"}]), **GOOD_FILES}),
    make_pack({"scenes-pack.json": _index([{**GOOD, "id": "../x"}]), **GOOD_FILES}),
    make_pack({"scenes-pack.json": _index([{**GOOD, "diorama_dark": None}]), **GOOD_FILES}),
    make_pack({"scenes-pack.json": _index([GOOD]), "pencil-x/sky-tall.webp": b"x"}),  # files missing
    make_pack({"scenes-pack.json": _index([GOOD]), **GOOD_FILES, "other/thing.webp": b"x"}),  # stray entry
    make_pack({"scenes-pack.json": _index([GOOD, GOOD]), **GOOD_FILES}),
])
def test_a_bad_pack_is_refused_and_nothing_is_written(host, local, bad):
    (local / "scenes.pack").write_bytes(bad)
    with pytest.raises(P.PublishError):
        run(host, "publish", "--src", str(local))
    assert host.store.list() == []


def test_a_good_hand_made_pack_passes():
    assert P.check_scene_pack(make_pack({"scenes-pack.json": _index([GOOD]), **GOOD_FILES})) == ["pencil-x"]


def test_read_back_checks_the_pack(host, local, assets):
    build_into(local, assets, "pencil-test-a")
    run(host, "publish", "--src", str(local))
    m = manifest(host)
    bad = make_pack({"x.webp": b"x"})
    host.store.put(m["files"]["scenes"]["url"], bad)
    m["files"]["scenes"].update(sha256=P.sha256(bad), bytes=len(bad))
    host.store.put("manifest.json", P.dumps(m))
    rec = json.loads(host.store.get("releases/v9003.json"))
    with pytest.raises(P.PublishError, match="scenes-pack.json"):
        P.verify_roundtrip(host, P.Release(m["version"], m, {}, rec, []))


def test_status_lists_the_pack(host, local, assets):
    build_into(local, assets, "pencil-test-a")
    run(host, "publish", "--src", str(local))
    rc, lines = run(host, "status")
    assert any(line.strip().startswith("scenes ") and ".pack" in line for line in lines)


def test_the_entries_other_than_scenes_stay_as_before(host, local, assets):
    """An app from before the scene pack reads `catalog`, `images`, `vectors`, `model`, `sponsors`: a pack must not
    change them (the app ignores the unknown `scenes` key, see test/models/manifest_test.dart)."""
    run(host, "publish", "--src", str(local))
    before = {k: v for k, v in manifest(host)["files"].items() if k != "catalog"}
    build_into(local, assets, "pencil-test-a")
    run(host, "publish", "--src", str(local))
    after = manifest(host)["files"]
    assert {k: v for k, v in after.items() if k not in ("catalog", "scenes")} == before
    assert set(after) == set(before) | {"catalog", "scenes"}
