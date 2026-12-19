import json

import pytest
from conftest import run, write_local

import publish as P


def manifest(host):
    return json.loads(host.store.get("manifest.json"))


def test_first_publish_writes_objects_then_manifest(host, local):
    rc, _ = run(host, "publish", "--src", str(local))
    assert rc == 0
    m = manifest(host)
    assert m["version"] == 9003 and m["images_enabled"] is True
    assert set(m["files"]) == {"catalog", "images", "vectors", "model"}
    for f in m["files"].values():
        data = host.store.get(f["url"])
        assert P.sha256(data) == f["sha256"] and len(data) == f["bytes"]
    cat = json.loads(host.store.get(m["files"]["catalog"]["url"]))
    assert cat["version"] == 9003
    assert host.store.get("releases/v9003.json")
    assert json.loads(host.store.get("denylist.json")) == {"entries": []}


def test_manifest_is_written_last(host, local, monkeypatch):
    order = []
    orig = P.DirStore.put

    def spy(self, key, *a, **k):
        order.append(key)
        return orig(self, key, *a, **k)

    monkeypatch.setattr(P.DirStore, "put", spy)
    run(host, "publish", "--src", str(local))
    assert order[-1] == "manifest.json" and order.count("manifest.json") == 1


def test_dry_run_writes_nothing(host, local):
    rc, lines = run(host, "publish", "--src", str(local), "--dry-run")
    assert rc == 0 and host.store.list() == []
    assert any("UPLOAD" in x for x in lines) and any("dry run" in x for x in lines)


def test_second_publish_without_change_does_nothing(host, local):
    run(host, "publish", "--src", str(local))
    rc, lines = run(host, "publish", "--src", str(local))
    assert rc == 0 and manifest(host)["version"] == 9003
    assert any("nothing changed" in x for x in lines)


def test_changed_pack_bumps_versions_and_keeps_old_until_pruned(host, tmp_path, local):
    run(host, "publish", "--src", str(local))
    first = manifest(host)
    write_local(local, tag="b")
    run(host, "publish", "--src", str(local))
    m = manifest(host)
    assert m["version"] == 9004
    assert m["files"]["images"]["version"] == first["files"]["images"]["version"] + 1
    assert host.store.size(first["files"]["images"]["url"])  # still kept for rollback


def test_refuses_when_local_manifest_disagrees(host, local):
    (local / "images.pack").write_bytes((local / "images.pack").read_bytes() + b"x")
    with pytest.raises(P.PublishError, match="rebake"):
        run(host, "publish", "--src", str(local))
    assert host.store.list() == []


def test_refuses_fresh_files(host, local):
    with pytest.raises(P.PublishError, match="rebake may be running"):
        P.load_local(local, min_age=3600)


def test_refuses_vectors_for_another_model(host, local):
    (local / "recognition/model.tflite").write_bytes(b"other model")
    with pytest.raises(P.PublishError, match="another model"):
        run(host, "publish", "--src", str(local))


def test_refuses_pack_catalog_mismatch(local):
    cat = json.loads((local / "catalog.json").read_text())
    cat["mugs"][0]["image"] = "nope.webp"
    cb = json.dumps(cat).encode()
    (local / "catalog.json").write_bytes(cb)
    man = json.loads((local / "manifest.json").read_text())
    man["files"]["catalog"]["sha256"] = P.sha256(cb)
    (local / "manifest.json").write_text(json.dumps(man))
    with pytest.raises(P.PublishError, match="missing from the pack"):
        P.load_local(local, min_age=0)


def test_failed_readback_leaves_manifest_alone(host, local):
    run(host, "publish", "--src", str(local))
    before = host.store.get("manifest.json")
    write_local(local, tag="b")
    real = host.fetch

    def bad(key):
        data = real(key)
        return data[:-1] if key.startswith("images.") and data else data

    host.fetch = bad
    with pytest.raises(P.PublishError, match="does not read back"):
        run(host, "publish", "--src", str(local))
    assert host.store.get("manifest.json") == before


def test_failed_manifest_roundtrip_restores_old_manifest(host, local):
    run(host, "publish", "--src", str(local))
    before = host.store.get("manifest.json")
    write_local(local, tag="b")
    real = host.fetch
    host.fetch = lambda k: b'{"version": 1, "files": {}}' if k == "manifest.json" else real(k)
    with pytest.raises(P.PublishError, match="previous manifest.json was restored"):
        run(host, "publish", "--src", str(local))
    assert host.store.get("manifest.json") == before


def test_keeps_last_n_releases_and_prunes_objects(host, local):
    for tag in "abcde":
        write_local(local, tag=tag)
        run(host, "publish", "--src", str(local), "--keep", "3")
    assert sorted(host.releases()) == [9005, 9006, 9007]
    packs = [k for k in host.store.list() if k.startswith("images.")]
    assert len(packs) == 3


def test_rollback_republishes_old_bytes_as_higher_version(host, local):
    run(host, "publish", "--src", str(local))
    old = manifest(host)
    write_local(local, tag="b", ids=("m-1", "m-2"))
    run(host, "publish", "--src", str(local))
    bad = manifest(host)
    assert bad["version"] == 9004
    rc, _ = run(host, "rollback")
    assert rc == 0
    m = manifest(host)
    assert m["version"] == 9005 > bad["version"]
    assert m["files"]["images"]["sha256"] == old["files"]["images"]["sha256"]
    assert m["files"]["images"]["url"] == old["files"]["images"]["url"]
    assert m["files"]["images"]["version"] > bad["files"]["images"]["version"]
    cat = json.loads(host.store.get(m["files"]["catalog"]["url"]))
    assert cat["version"] == 9005 and [x["id"] for x in cat["mugs"]] == ["m-1", "m-2", "m-3"]


def test_rollback_to_named_version_and_dry_run(host, local):
    run(host, "publish", "--src", str(local))
    for tag in "bc":
        write_local(local, tag=tag)
        run(host, "publish", "--src", str(local))
    before = host.store.list()
    rc, _ = run(host, "rollback", "--to", "9003", "--dry-run")
    assert rc == 0 and host.store.list() == before
    run(host, "rollback", "--to", "9003")
    assert manifest(host)["version"] == 9006


def test_rollback_with_one_release_fails(host, local):
    run(host, "publish", "--src", str(local))
    with pytest.raises(P.PublishError, match="no older release"):
        run(host, "rollback")


def test_takedown_drops_picture_denylists_and_purges(host, local):
    run(host, "publish", "--src", str(local))
    old_pack_key = manifest(host)["files"]["images"]["url"]
    write_local(local, tag="b")
    run(host, "publish", "--src", str(local))
    rc, _ = run(host, "takedown", "m-2", "--src", str(local), "--reason", "notice")
    assert rc == 0
    m = manifest(host)
    cat = json.loads(host.store.get(m["files"]["catalog"]["url"]))
    assert "image" not in next(x for x in cat["mugs"] if x["id"] == "m-2")
    names = {e["name"] for e in P.read_pack_names(host.store.get(m["files"]["images"]["url"]))}
    assert names == {"m-1.webp", "m-3.webp"}
    assert [d["id"] for d in host.denylist()] == ["m-2"]
    # Every older pack held the picture: all gone, and so are the releases that point at them.
    assert host.store.get(old_pack_key) is None
    assert [k for k in host.store.list() if k.startswith("images.")] == [m["files"]["images"]["url"]]
    assert sorted(host.releases()) == [m["version"]]
    # The local folder was edited the same way and a later publish keeps it that way.
    assert json.loads((local / "denylist.json").read_text())["entries"][0]["id"] == "m-2"
    rc, lines = run(host, "publish", "--src", str(local))
    assert any("nothing changed" in x for x in lines)


def test_rollback_refuses_denylisted_picture(host, local):
    run(host, "publish", "--src", str(local))
    first = manifest(host)
    # Denylist m-2 on the host without touching the old release.
    host.store.put("denylist.json", P.dumps({"entries": [{"id": "m-2", "image": "m-2.webp"}]}))
    write_local(local, tag="b")
    d = json.loads(P.dumps({"entries": [{"id": "m-2", "image": "m-2.webp"}]}))
    cat = json.loads((local / "catalog.json").read_text())
    for x in cat["mugs"]:
        x.pop("image") if x["id"] == "m-2" else None
    cb = json.dumps(cat).encode()
    (local / "catalog.json").write_bytes(cb)
    (local / "images.pack").write_bytes(P.pack_without((local / "images.pack").read_bytes(), {"m-2.webp"}))
    man = json.loads((local / "manifest.json").read_text())
    man["files"]["catalog"]["sha256"] = P.sha256(cb)
    man["files"]["images"]["sha256"] = P.sha256((local / "images.pack").read_bytes())
    (local / "manifest.json").write_text(json.dumps(man))
    (local / "denylist.json").write_text(json.dumps(d))
    run(host, "publish", "--src", str(local))
    assert first["version"] < manifest(host)["version"]
    with pytest.raises(P.PublishError, match="denylisted"):
        run(host, "rollback", "--to", str(first["version"]))


def test_publish_refuses_denylisted_picture_in_catalog(host, local):
    (local / "denylist.json").write_text(json.dumps({"entries": [{"id": "m-1"}]}))
    with pytest.raises(P.PublishError, match="denylisted"):
        run(host, "publish", "--src", str(local))


def test_kill_switch_keeps_version_and_survives_next_publish(host, local):
    run(host, "publish", "--src", str(local))
    run(host, "images", "off")
    m = manifest(host)
    assert m["images_enabled"] is False and m["version"] == 9003
    write_local(local, tag="b")
    run(host, "publish", "--src", str(local))
    assert manifest(host)["images_enabled"] is False
    run(host, "images", "on")
    assert manifest(host)["images_enabled"] is True


def test_old_app_fields_unchanged(host, local):
    """The app reads files.catalog and files.images the same way as before."""
    run(host, "publish", "--src", str(local))
    m = manifest(host)
    assert m["schema"] == 1 and {"url", "sha256"} <= set(m["files"]["catalog"])
    assert {"url", "sha256", "bytes", "version"} <= set(m["files"]["images"])


def test_cache_headers_by_kind():
    assert P.kind_of("manifest.json")[1].startswith("public, max-age=60")
    assert "immutable" in P.kind_of("images.abc.pack")[1]
    assert P.kind_of("releases/v1.json")[1] == "no-cache"


def test_no_credentials_message(monkeypatch, tmp_path):
    monkeypatch.setenv("HOME", str(tmp_path))
    for v in ("MUKI_R2_ACCOUNT_ID", "MUKI_R2_ACCESS_KEY_ID", "MUKI_R2_SECRET_ACCESS_KEY"):
        monkeypatch.delenv(v, raising=False)
    with pytest.raises(P.PublishError, match="no credentials"):
        P.open_store(None, "b")


def test_vec_parser_reads_ids():
    from conftest import make_vec

    info = P.parse_vec(make_vec(["a", "b"], b"model"))
    assert info.ids == ["a", "b"] and info.model_bytes == 5
    with pytest.raises(P.PublishError):
        P.parse_vec(b"MKVC")


def test_first_publish_continues_the_pack_version_phones_were_given(host, local):
    run(host, "publish", "--src", str(local))
    assert manifest(host)["files"]["images"]["version"] == 2  # conftest local manifest says 2
