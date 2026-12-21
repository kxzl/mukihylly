"""The ways a taken-down picture, a rolled-back release or a half-built folder could reach phones."""

import json
import shutil
from pathlib import Path

import pytest
from conftest import run, write_local

import publish as P


def manifest(host):
    return json.loads(host.store.get("manifest.json"))


def live_catalog(host):
    return json.loads(host.store.get(manifest(host)["files"]["catalog"]["url"]))


def pictures_on_host(host):
    """Entry names of every image pack object on the host."""
    packs = [k for k in host.store.list("images.") if k.endswith(".pack")]
    return {e["name"] for k in packs for e in P.read_pack_names(host.store.get(k))}


def assert_taken_down(host, mug="m-1"):
    assert f"{mug}.webp" not in pictures_on_host(host)
    assert "image" not in next(m for m in live_catalog(host)["mugs"] if m["id"] == mug)
    for r in host.releases().values():
        if not r.get("failed"):
            assert f"{mug}.webp" not in r["image_names"]
    assert [d["id"] for d in host.denylist()] == [mug]


# ---- 1: a denylisted picture never comes back


def test_publish_refuses_a_picture_denylisted_on_the_host(host, local, tmp_path):
    run(host, "publish", "--src", str(local))
    run(host, "takedown", "m-1", "--src", str(local))
    before = host.store.get("manifest.json")
    rebuilt = write_local(tmp_path / "rebuilt", tag="b")  # no denylist.json
    with pytest.raises(P.PublishError, match="denylisted"):
        run(host, "publish", "--src", str(rebuilt))
    assert host.store.get("manifest.json") == before
    assert_taken_down(host)


def test_the_same_picture_under_another_id_is_refused(host, local, tmp_path):
    run(host, "publish", "--src", str(local))
    run(host, "takedown", "m-1", "--src", str(local))
    renamed = write_local(tmp_path / "renamed", ids=("m-2", "m-3", "m-9"))
    blob = b"pic-m-1-a" * 10  # the bytes of the taken-down picture, as write_local makes them
    pack = (renamed / "images.pack").read_bytes().replace(b"pic-m-9-a" * 10, blob)
    (renamed / "images.pack").write_bytes(pack)
    man = json.loads((renamed / "manifest.json").read_text())
    man["files"]["images"]["sha256"] = P.sha256(pack)
    (renamed / "manifest.json").write_text(json.dumps(man))
    with pytest.raises(P.PublishError, match="denylisted"):
        run(host, "publish", "--src", str(renamed), "--allow-removals")


def test_an_old_denylist_entry_is_still_honoured(host, local):
    host.store.put("denylist.json", P.dumps({"entries": [{"id": "m-1"}]}))
    with pytest.raises(P.PublishError, match="denylisted"):
        run(host, "publish", "--src", str(local))


# ---- 2: a takedown finishes from any step


class Killed(BaseException):
    """The process dies: no `except Exception` sees it."""


def test_takedown_interrupted_at_any_write_finishes_on_the_next_run(tmp_path, monkeypatch):
    base_host, base_local = tmp_path / "base-host", write_local(tmp_path / "base-local")
    h = P.Host(P.DirStore(base_host))
    run(h, "publish", "--src", str(base_local))
    write_local(base_local, tag="b")
    run(h, "publish", "--src", str(base_local))
    real = {"put": P.DirStore.put, "delete": P.DirStore.delete, "file": getattr(P, "write_file", None)}
    for n in range(1, 40):
        d = tmp_path / f"run{n}"
        shutil.copytree(base_host, d / "host")
        shutil.copytree(base_local, d / "local")
        host, local = P.Host(P.DirStore(d / "host")), d / "local"
        left = [n]

        def dying(fn):
            def call(*a, **k):
                left[0] -= 1
                if left[0] == 0:
                    raise Killed
                return fn(*a, **k)

            return call

        with monkeypatch.context() as m:
            m.setattr(P.DirStore, "put", dying(real["put"]))
            m.setattr(P.DirStore, "delete", dying(real["delete"]))
            m.setattr(P, "write_file", dying(real["file"]), raising=False)
            try:
                run(host, "takedown", "m-1", "--src", str(local))
                finished = True
            except Killed:
                finished = False
        run(host, "takedown", "m-1", "--src", str(local))
        assert_taken_down(host)
        P.load_local(local, min_age=0)  # the local folder is consistent again
        assert "m-1.webp" not in {e["name"] for e in P.read_pack_names((local / "images.pack").read_bytes())}
        if finished:
            assert n > 8  # the loop did reach every write
            return
    pytest.fail("the takedown never ran to the end")


def test_retried_takedown_deletes_the_old_packs(host, local):
    run(host, "publish", "--src", str(local))
    old = manifest(host)["files"]["images"]["url"]
    real = host.fetch
    host.fetch = lambda k: None if k.startswith("catalog.v") else real(k)
    with pytest.raises(P.PublishError):
        run(host, "takedown", "m-1", "--src", str(local))
    host.fetch = real
    run(host, "takedown", "m-1", "--src", str(local))
    assert host.store.get(old) is None
    assert_taken_down(host)


def test_no_publish_then_publish_cleans_up(host, local):
    run(host, "publish", "--src", str(local))
    old = manifest(host)["files"]["images"]["url"]
    run(host, "takedown", "m-1", "--src", str(local), "--no-publish")
    assert host.denylist() == [] and host.store.get(old)  # nothing on the host yet
    run(host, "publish", "--src", str(local))
    assert host.store.get(old) is None
    assert_taken_down(host)


def test_publish_with_nothing_new_finishes_a_cut_short_clean_up(host, local):
    run(host, "publish", "--src", str(local))
    old = manifest(host)["files"]["images"]["url"]
    pack = host.store.get(old)
    run(host, "takedown", "m-1", "--src", str(local))
    host.store.put(old, pack)  # as if the delete never happened
    run(host, "publish", "--src", str(local))
    assert host.store.get(old) is None


# ---- 9: a takedown publishes the takedown only


def test_takedown_does_not_publish_local_work(host, local):
    run(host, "publish", "--src", str(local))
    good = live_catalog(host)
    write_local(local, tag="bad", ids=("m-1", "m-2", "m-3", "m-4"))
    run(host, "publish", "--src", str(local))
    run(host, "rollback")  # the folder still holds the bad build
    run(host, "takedown", "m-1", "--src", str(local))
    assert [m["id"] for m in live_catalog(host)["mugs"]] == [m["id"] for m in good["mugs"]]
    pack = host.store.get(manifest(host)["files"]["images"]["url"])
    assert b"-bad" not in pack and b"pic-m-2-a" in pack
    assert_taken_down(host)


# ---- 6: rolled back stays rolled back


def test_second_rollback_does_not_bring_the_bad_release_back(host, local):
    run(host, "publish", "--src", str(local))
    write_local(local, tag="bad")
    run(host, "publish", "--src", str(local))
    run(host, "rollback")
    with pytest.raises(P.PublishError, match="no older release"):
        run(host, "rollback")


def test_rollback_after_more_publishes_skips_the_rolled_back_one(host, local):
    for tag in ("a", "b", "bad"):
        write_local(local, tag=tag)
        run(host, "publish", "--src", str(local))
    run(host, "rollback")  # to b
    write_local(local, tag="c")
    run(host, "publish", "--src", str(local))
    for want in (b"-b", b"-a"):  # b, then a; never the bad one
        run(host, "rollback")
        pack = host.store.get(manifest(host)["files"]["images"]["url"])
        assert want in pack and b"-bad" not in pack


def test_takedown_keeps_the_rolled_back_list(host, local):
    run(host, "publish", "--src", str(local), "--no-recognition")
    write_local(local, tag="bad", ids=("m-2", "m-3"))  # the bad build never held m-1
    run(host, "publish", "--src", str(local), "--no-recognition", "--allow-removals")
    run(host, "rollback")
    run(host, "takedown", "m-1", "--src", str(local))
    with pytest.raises(P.PublishError, match="no older release"):
        run(host, "rollback")


# ---- 7: removals need a flag


def test_refuses_missing_and_empty_catalogs(host, local):
    run(host, "publish", "--src", str(local))
    before = host.store.get("manifest.json")
    write_local(local, ids=("m-1",))
    with pytest.raises(P.PublishError, match=r"2 live mugs are missing.*'m-2', 'm-3'"):
        run(host, "publish", "--src", str(local))
    write_local(local, ids=())
    with pytest.raises(P.PublishError, match="empty"):
        run(host, "publish", "--src", str(local), "--no-recognition")
    assert host.store.get("manifest.json") == before
    write_local(local, ids=("m-1",))
    _, lines = run(host, "publish", "--src", str(local), "--allow-removals")
    assert any("'m-2', 'm-3'" in x for x in lines) and [m["id"] for m in live_catalog(host)["mugs"]] == ["m-1"]


def test_refuses_an_empty_first_publish(host, tmp_path):
    empty = write_local(tmp_path / "empty", ids=())
    with pytest.raises(P.PublishError, match="empty"):
        run(host, "publish", "--src", str(empty), "--no-recognition")


# ---- 14: a version number is used once


def test_version_of_a_failed_publish_is_not_reused(host, local):
    run(host, "publish", "--src", str(local))
    write_local(local, tag="b")
    real = host.fetch
    host.fetch = lambda k: b'{"version": 1, "files": {}}' if k == "manifest.json" else real(k)
    with pytest.raises(P.PublishError, match="restored"):
        run(host, "publish", "--src", str(local))
    host.fetch = real
    failed = host.store.get("catalog.v9004.json")
    write_local(local, tag="c")
    run(host, "publish", "--src", str(local))
    m = manifest(host)
    assert m["version"] == 9005 and m["files"]["images"]["version"] == 4
    assert host.store.get("catalog.v9004.json") in (None, failed)
    # And rollback never picks the release that was not verified.
    run(host, "rollback")
    assert b"-a" in host.store.get(manifest(host)["files"]["images"]["url"])


# ---- dry runs


@pytest.mark.parametrize("cmd", [("publish",), ("rollback",), ("takedown", "m-1")])
def test_dry_run_names_every_write_and_delete_and_does_none(host, local, cmd):
    run(host, "publish", "--src", str(local))
    write_local(local, tag="b")
    run(host, "publish", "--src", str(local))
    write_local(local, tag="c")

    def snapshot():
        files = [p for d in (host.store.root, local) for p in sorted(Path(d).rglob("*")) if p.is_file()]
        return {str(p): p.read_bytes() for p in files}

    before, keys = snapshot(), set(host.store.list())
    argv = [*cmd, "--src", str(local)] if cmd[0] != "rollback" else list(cmd)
    _, lines = run(host, *argv, "--keep", "1", "--dry-run")
    assert snapshot() == before
    said = "\n".join(lines)
    run(host, *argv, "--keep", "1")
    for k in set(host.store.list()) - keys:
        assert k in said, f"{k} was written but not announced"
    deleted = keys - set(host.store.list())
    assert deleted
    for k in deleted:
        assert f"DELETE {k}" in said
