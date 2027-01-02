"""Two runs at once, runs that are cut short, and what each guard in prune is there for."""

import argparse
import json
import shutil

import pytest
from conftest import run, write_local
from test_safety import Killed, assert_taken_down, manifest

import publish as P


def live_pack(host):
    return host.store.get(manifest(host)["files"]["images"]["url"])


def assert_live_files(host):
    for f in manifest(host)["files"].values():
        data = host.store.get(f["url"])
        assert data is not None and P.sha256(data) == f["sha256"], f["url"]


def once_during(host, prefix, action):
    """Runs `action` the first time `host` reads back an object whose key starts with `prefix`."""
    real, done = host.fetch, []

    def fetch(key):
        if key.startswith(prefix) and not done:
            done.append(1)
            action()
        return real(key)

    host.fetch = fetch


def lying_manifest(host):
    """The round trip fails: the manifest reads back wrong."""
    real = host.fetch
    host.fetch = lambda k: b'{"version": 1, "files": {}}' if k == "manifest.json" else real(k)
    return lambda: setattr(host, "fetch", real)


def publish(host, local, tag, **kw):
    write_local(local, tag=tag, **kw)
    return run(host, "publish", "--src", str(local))


def killed_at(monkeypatch, host, local, key, *argv):
    """Runs a command that dies when it is about to write `key`."""
    real = P.DirStore.put

    def put(self, k, *a, **kw):
        if k.startswith(key):
            raise Killed
        return real(self, k, *a, **kw)

    with monkeypatch.context() as m:
        m.setattr(P.DirStore, "put", put)
        with pytest.raises(Killed):
            run(host, *argv)


# ---- M1: a run that overlaps another


@pytest.mark.parametrize("trigger", ["catalog.v", "images.", "model."])
def test_takedown_during_a_publish_stops_the_publish(host, local, tmp_path, trigger):
    run(host, "publish", "--src", str(local))
    other = write_local(tmp_path / "other", tag="new")
    once_during(host, trigger, lambda: run(P.Host(host.store), "takedown", "m-1", "--src", str(local)))
    with pytest.raises(P.PublishError, match="another run"):
        run(host, "publish", "--src", str(other))
    assert_taken_down(host)
    assert_live_files(host)


def test_takedown_while_a_publish_plans_stops_before_the_first_upload(host, local, tmp_path):
    run(host, "publish", "--src", str(local))
    other = write_local(tmp_path / "other", tag="new")
    done = []

    def log(line):
        if line.startswith("version ") and not done:
            done.append(1)
            run(P.Host(host.store), "takedown", "m-1", "--src", str(local))

    a = argparse.Namespace(src=str(other), min_age=0, no_recognition=False, dry_run=False, force=False,
                           allow_removals=False, keep=10, credit_ok=[])
    with pytest.raises(P.PublishError, match="another run"):
        P.cmd_publish(host, a, log)
    assert_taken_down(host)
    assert_live_files(host)


def test_a_manifest_changed_during_the_uploads_stops_before_the_record(host, local):
    publish(host, local, "a")
    theirs = P.dumps({**manifest(host), "version": 9999})
    write_local(local, tag="b")
    once_during(host, "model.", lambda: host.store.put("manifest.json", theirs))
    with pytest.raises(P.PublishError, match="another run"):
        run(host, "publish", "--src", str(local))
    assert host.store.get("manifest.json") == theirs and sorted(host.releases()) == [9003]


def test_a_denylist_entry_written_during_the_uploads_stops_the_publish(host, local):
    run(host, "publish", "--src", str(local))
    before = host.store.get("manifest.json")
    write_local(local, tag="b")
    entry = P.dumps({"entries": [{"id": "m-1"}]})  # a takedown that has not written its manifest yet
    once_during(host, "images.", lambda: host.store.put("denylist.json", entry))
    with pytest.raises(P.PublishError, match="denylisted"):
        run(host, "publish", "--src", str(local))
    assert host.store.get("manifest.json") == before and host.store.get("denylist.json") == entry


@pytest.mark.parametrize("cmd", ["publish", "rollback"])
def test_images_off_during_a_release_stays_off(host, local, cmd):
    publish(host, local, "a")
    publish(host, local, "b")
    write_local(local, tag="c")
    once_during(host, "images.", lambda: run(P.Host(host.store), "images", "off"))
    run(host, *(["publish", "--src", str(local)] if cmd == "publish" else ["rollback"]))
    assert manifest(host)["version"] == 9005 and manifest(host)["images_enabled"] is False
    assert host.releases()[9005]["manifest"]["images_enabled"] is False


def test_a_failed_read_back_does_not_overwrite_another_runs_manifest(host, local):
    publish(host, local, "a")
    theirs = P.dumps({**manifest(host), "version": 9999})
    write_local(local, tag="b")
    real = host.fetch

    def fetch(key):
        if key == "manifest.json":
            host.store.put("manifest.json", theirs)
        return real(key)

    host.fetch = fetch
    with pytest.raises(P.PublishError, match="left as it is"):
        run(host, "publish", "--src", str(local))
    assert host.store.get("manifest.json") == theirs


# ---- M2, S3: what rollback may pick


def test_rollback_never_picks_a_release_that_was_killed_before_it_went_live(host, local, monkeypatch):
    publish(host, local, "a")
    write_local(local, tag="never")
    killed_at(monkeypatch, host, local, "manifest.json", "publish", "--src", str(local))
    with pytest.raises(P.PublishError, match="never went live"):
        run(host, "rollback", "--to", "9004")
    publish(host, local, "c")
    run(host, "rollback")
    assert b"-a" in live_pack(host)


@pytest.mark.parametrize("how", ["failed", "killed"])
def test_an_unfinished_rollback_does_not_mark_good_releases(host, local, monkeypatch, how):
    for tag in "abc":
        publish(host, local, tag)
    if how == "failed":
        heal = lying_manifest(host)
        with pytest.raises(P.PublishError, match="restored"):
            run(host, "rollback")
        heal()
    else:
        killed_at(monkeypatch, host, local, "manifest.json", "rollback")
    publish(host, local, "d")
    run(host, "rollback")
    assert b"-c" in live_pack(host)


# ---- S4, S5, S10: what prune keeps


def test_a_takedown_does_not_free_the_number_of_a_failed_publish(host, local):
    publish(host, local, "a")
    heal = lying_manifest(host)
    with pytest.raises(P.PublishError):
        publish(host, local, "a", ids=("m-1", "m-2", "m-3", "m-9"))
    heal()
    run(host, "takedown", "m-9", "--src", str(local))  # not live: nothing to publish, only clean-up
    write_local(local, tag="z")
    run(host, "publish", "--src", str(local), "--allow-removals")
    assert manifest(host)["version"] == 9005 and manifest(host)["files"]["images"]["version"] == 4


def test_nothing_changed_keeps_the_catalog_of_a_killed_upload(host, local, monkeypatch):
    publish(host, local, "a")
    write_local(local, tag="b")
    killed_at(monkeypatch, host, local, "images.", "publish", "--src", str(local))
    publish(host, local, "a")
    assert host.store.get("catalog.v9004.json")


def test_failed_records_do_not_use_up_the_kept_places(host, local):
    publish(host, local, "a")
    publish(host, local, "b")
    heal = lying_manifest(host)
    for i in range(3):
        with pytest.raises(P.PublishError):
            publish(host, local, f"f{i}")
    heal()
    write_local(local, tag="b")
    run(host, "publish", "--src", str(local), "--keep", "2")  # nothing changed: clean-up only
    assert {9003, 9004} <= set(host.releases())
    run(host, "rollback", "--keep", "2")
    assert b"-a" in live_pack(host)


def test_the_replaced_manifest_keeps_its_files_without_a_record(host, local):
    publish(host, local, "a")
    old = manifest(host)
    host.store.delete("releases/v9003.json")
    publish(host, local, "b")
    assert all(host.store.get(f["url"]) for f in old["files"].values())


# ---- S6


def test_a_failed_clean_up_says_the_version_is_live(host, local, monkeypatch):
    publish(host, local, "a")
    write_local(local, tag="b")

    def broken(*a, **k):
        raise OSError("network")

    monkeypatch.setattr(P, "prune", broken)
    with pytest.raises(P.PublishError, match="version 9004 IS live"):
        run(host, "publish", "--src", str(local))
    assert manifest(host)["version"] == 9004


# ---- S7, S8, and two smaller ones


def with_replaced(local, replaced):
    cat = json.loads((local / "catalog.json").read_text())
    cat["replaced"] = replaced
    data = json.dumps(cat).encode()
    (local / "catalog.json").write_bytes(data)
    man = json.loads((local / "manifest.json").read_text())
    man["files"]["catalog"]["sha256"] = P.sha256(data)
    (local / "manifest.json").write_text(json.dumps(man))


def test_takedown_takes_the_pictures_of_mugs_merged_into_this_one(host, local):
    publish(host, local, "a", ids=("old", "m-2"))
    write_local(local, tag="b", ids=("new", "m-2"))
    with_replaced(local, {"old": "mid", "mid": "new"})
    run(host, "publish", "--src", str(local))
    run(host, "takedown", "new", "--src", str(local))
    packs = [host.store.get(k) for k in host.store.list("images.")]
    assert not {"old.webp", "new.webp"} & {e["name"] for p in packs for e in P.read_pack_names(p)}
    assert [d["id"] for d in host.denylist()] == ["mid", "new", "old"]


def test_a_merge_into_a_mug_that_does_not_exist_is_a_removal(host, local):
    publish(host, local, "a")
    write_local(local, ids=("m-1",))
    with_replaced(local, {"m-2": "nowhere", "m-3": "m-1"})
    with pytest.raises(P.PublishError, match=r"would go: \['m-2'\]"):
        run(host, "publish", "--src", str(local))


def test_the_reason_stays_off_the_public_host(host, local):
    publish(host, local, "a")
    run(host, "takedown", "m-1", "--src", str(local), "--reason", "letter from Some Name")
    for key in host.store.list():
        assert b"Some Name" not in host.store.get(key), key
    assert "Some Name" in (local / "denylist.json").read_text()
    _, lines = run(host, "publish", "--src", str(local))
    assert any("nothing changed" in x for x in lines)


def test_takedown_does_not_bless_a_half_built_folder(host, local, tmp_path):
    publish(host, local, "a")
    rebake = write_local(tmp_path / "rebake", tag="new")
    shutil.copy(rebake / "images.pack", local / "images.pack")  # finish.py not run yet
    run(host, "takedown", "m-1", "--src", str(local))
    with pytest.raises(P.PublishError, match="rebake"):
        P.load_local(local, min_age=0)


# ---- the guards


def test_prune_never_deletes_live_files(host, local):
    publish(host, local, "a")
    host.store.put("denylist.json", P.dumps({"entries": [{"id": "m-1"}]}))  # a takedown whose release failed
    host.store.delete("releases/v9003.json")
    P.prune(host, log=lambda _: None)
    assert_live_files(host)


def test_takedown_denylists_on_the_host_before_it_releases(host, local):
    publish(host, local, "a")
    lying_manifest(host)
    with pytest.raises(P.PublishError, match="restored"):
        run(host, "takedown", "m-1", "--src", str(local))
    (local / "denylist.json").unlink()
    assert [d["id"] for d in host.denylist()] == ["m-1"]


def test_prune_drops_a_record_that_names_the_picture_when_its_pack_is_gone(host, local):
    publish(host, local, "a")
    old = manifest(host)["files"]["images"]["url"]
    write_local(local, tag="b", ids=("m-2", "m-3"))
    run(host, "publish", "--src", str(local), "--allow-removals")
    host.store.delete(old)
    host.store.put("denylist.json", P.dumps({"entries": [{"id": "m-1"}]}))
    P.prune(host, log=lambda _: None)
    assert sorted(host.releases()) == [9004]


def test_prune_drops_a_pack_nothing_can_read(host, local):
    publish(host, local, "a", ids=("m-2",))
    host.store.put("images.deadbeef0000.pack", b"MKHPjunk")
    host.store.put("releases/v9002.json", P.dumps({**host.releases()[9003], "version": 9002, "manifest": {
        "files": {"images": {"url": "images.deadbeef0000.pack"}}}}))
    host.store.put("denylist.json", P.dumps({"entries": [{"id": "m-1"}]}))
    P.prune(host, log=lambda _: None)
    assert host.store.get("images.deadbeef0000.pack") is None


def test_a_left_over_catalog_file_takes_its_number(host, local):
    host.store.put("catalog.v9010.json", b"{}")
    publish(host, local, "a")
    assert manifest(host)["version"] == 9011


# ---- killed at every write, then run again


@pytest.mark.parametrize("cmd", ["publish", "rollback", "takedown"])
def test_killed_at_every_write_and_run_again(tmp_path, monkeypatch, cmd):
    base_host, base_local = tmp_path / "host", write_local(tmp_path / "local")
    h = P.Host(P.DirStore(base_host))
    for tag in "abc":
        publish(h, base_local, tag)
    write_local(base_local, tag="d")
    real = P.DirStore.put, P.DirStore.delete, P.write_file
    for n in range(1, 60):
        d = tmp_path / f"run{n}"
        shutil.copytree(base_host, d / "host")
        shutil.copytree(base_local, d / "local")
        host = P.Host(P.DirStore(d / "host"))
        argv = {"publish": ["publish"], "rollback": ["rollback"], "takedown": ["takedown", "m-1"]}[cmd]
        argv += ["--src", str(d / "local"), "--keep", "2"]
        left = [n]

        def dying(fn):
            def call(*a, **k):
                left[0] -= 1
                if left[0] == 0:
                    raise Killed
                return fn(*a, **k)

            return call

        finished = True
        with monkeypatch.context() as m:
            m.setattr(P.DirStore, "put", dying(real[0]))
            m.setattr(P.DirStore, "delete", dying(real[1]))
            m.setattr(P, "write_file", dying(real[2]))
            try:
                run(host, *argv)
            except Killed:
                finished = False
        assert_live_files(host)
        version = manifest(host)["version"]
        try:
            run(host, *argv)
        except P.PublishError as e:  # a second rollback may have nowhere left to go
            assert cmd == "rollback" and "no older release" in str(e)
        assert_live_files(host)
        assert manifest(host)["version"] >= version
        pack = live_pack(host)
        want = {"publish": b"pic-m-2-d", "rollback": None, "takedown": b"pic-m-2-c"}[cmd]
        if want:
            assert want in pack
        else:
            assert b"pic-m-2-a" in pack or b"pic-m-2-b" in pack
        if cmd == "takedown":
            assert_taken_down(host)
        if finished:
            assert n > 2
            return
    pytest.fail("never ran to the end")


# ---- the real command line, and the R2 store on a fake client


def test_the_command_line(tmp_path, local, capsys):
    store = ["--store", f"dir:{tmp_path / 'host'}"]
    src = ["--src", str(local)]
    for argv in (
        ["publish", *src, "--min-age", "0", "--dry-run"],
        ["publish", *src, "--min-age", "0"],
        ["takedown", "m-1", *src, "--reason", "x", "--dry-run"],
        ["takedown", "m-1", *src, "--reason", "x"],
        ["images", "off", "--dry-run"],
        ["status"],
    ):
        assert P.main([*store, *argv]) == 0, argv
    assert "live: version 9004" in capsys.readouterr().out
    assert P.main([*store, "rollback"]) == 1
    write_local(local, ids=("m-2",))
    assert P.main([*store, "publish", *src, "--min-age", "0"]) == 1
    assert "--allow-removals" in capsys.readouterr().err
    assert P.main([*store, "publish", *src, "--min-age", "0", "--allow-removals"]) == 0


class Missing(Exception):
    response = {"Error": {"Code": "NoSuchKey"}}


class FakeS3:
    def __init__(self):
        self.objects = {}

    def put_object(self, Bucket, Key, Body, ContentType, CacheControl):
        self.objects[Key] = (Body, ContentType, CacheControl)

    def get_object(self, Bucket, Key):
        if Key not in self.objects:
            raise Missing
        return {"Body": argparse.Namespace(read=lambda: self.objects[Key][0])}

    def head_object(self, Bucket, Key):
        if Key not in self.objects:
            raise Missing
        return {"ContentLength": len(self.objects[Key][0])}

    def delete_object(self, Bucket, Key):
        self.objects.pop(Key, None)

    def list_objects_v2(self, Bucket, Prefix, ContinuationToken="0"):
        keys = sorted(k for k in self.objects if k.startswith(Prefix))
        start = int(ContinuationToken)
        page = {"Contents": [{"Key": k} for k in keys[start : start + 1000]], "IsTruncated": start + 1000 < len(keys)}
        if page["IsTruncated"]:
            page["NextContinuationToken"] = str(start + 1000)
        return page


def fake_s3_store():
    store = P.S3Store.__new__(P.S3Store)  # __init__ needs boto3
    store.bucket, store.s3 = "b", FakeS3()
    return store


def test_s3_store_pages_and_reports_missing_keys():
    store = fake_s3_store()
    keys = [f"k{i:05}" for i in range(2500)]
    for k in keys:
        store.put(k, b"x")
    assert store.list("") == keys
    assert store.get("nope") is None and store.size("nope") is None and store.size(keys[0]) == 1
    store.delete(keys[0])
    assert store.get(keys[0]) is None


def test_s3_store_gets_the_headers_by_kind(local):
    store = fake_s3_store()
    run(P.Host(store), "publish", "--src", str(local))
    run(P.Host(store), "takedown", "m-1", "--src", str(local))
    for key, (_, content_type, cache) in store.s3.objects.items():
        assert (content_type, cache) == P.kind_of(key), key
    assert "max-age=60" in store.s3.objects["manifest.json"][2]
    assert "immutable" in store.s3.objects["catalog.v9004.json"][2]
    assert store.s3.objects["denylist.json"][2] == "no-cache"
