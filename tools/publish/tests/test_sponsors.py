import json

import pytest
from conftest import run

import publish as P


def sponsors_doc(*names, updated="2026-12-20"):
    return json.dumps({"schema": 1, "updated": updated, "sponsors": [{"name": n} for n in names]}).encode()


def manifest(host):
    return json.loads(host.store.get("manifest.json"))


def test_sponsors_file_becomes_an_immutable_manifest_entry(host, local):
    doc = sponsors_doc("Anna", "Bob")
    (local / "sponsors.json").write_bytes(doc)
    rc, _ = run(host, "publish", "--src", str(local))
    assert rc == 0
    f = manifest(host)["files"]["sponsors"]
    assert f == {"url": f"sponsors.{P.sha256(doc)[:12]}.json", "sha256": P.sha256(doc), "bytes": len(doc)}
    assert host.store.get(f["url"]) == doc
    assert P.kind_of(f["url"]) == (P.JSON, P.CACHE_FOREVER)
    assert json.loads(host.store.get("releases/v9003.json"))["content"]["sponsors"] == P.sha256(doc)


def test_no_sponsors_file_means_no_entry(host, local):
    run(host, "publish", "--src", str(local))
    assert "sponsors" not in manifest(host)["files"]


def test_manifest_is_still_written_last_with_sponsors(host, local, monkeypatch):
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna"))
    order = []
    orig = P.DirStore.put
    monkeypatch.setattr(P.DirStore, "put", lambda self, key, *a, **k: (order.append(key), orig(self, key, *a, **k))[1])
    run(host, "publish", "--src", str(local))
    assert order[-1] == "manifest.json" and any(k.startswith("sponsors.") for k in order[:-1])


def test_a_new_list_alone_publishes_a_new_version(host, local):
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna"))
    run(host, "publish", "--src", str(local))
    rc, lines = run(host, "publish", "--src", str(local))
    assert any("nothing changed" in x for x in lines) and manifest(host)["version"] == 9003
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna", "Bob"))
    run(host, "publish", "--src", str(local))
    assert manifest(host)["version"] == 9004


def test_a_publish_without_a_list_keeps_the_live_one(host, local):
    doc = sponsors_doc("Anna")
    (local / "sponsors.json").write_bytes(doc)
    run(host, "publish", "--src", str(local))
    (local / "sponsors.json").unlink()
    rc, lines = run(host, "publish", "--src", str(local), "--force")
    f = manifest(host)["files"]["sponsors"]
    assert manifest(host)["version"] == 9004 and f["sha256"] == P.sha256(doc)


def test_old_list_object_is_pruned_when_no_release_keeps_it(host, local):
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna"))
    run(host, "publish", "--src", str(local))
    first = manifest(host)["files"]["sponsors"]["url"]
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna", "Bob"))
    run(host, "publish", "--src", str(local))
    assert host.store.size(first)  # still in a kept release, so rollback works
    P.prune(host, keep=1, log=lambda *_: None)
    assert host.store.size(first) is None
    assert host.store.size(manifest(host)["files"]["sponsors"]["url"])


@pytest.mark.parametrize("bad", [b"not json", b'{"schema":2,"sponsors":[]}', b'{"schema":1}',
                                 b'{"schema":1,"sponsors":[{"login":"x"}]}', b'{"schema":1,"sponsors":["Anna"]}'])
def test_a_bad_list_is_refused_and_nothing_is_written(host, local, bad):
    (local / "sponsors.json").write_bytes(bad)
    with pytest.raises(P.PublishError, match="sponsors"):
        run(host, "publish", "--src", str(local))
    assert host.store.list() == []


def test_read_back_checks_the_list(host, local):
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna"))
    run(host, "publish", "--src", str(local))
    m = manifest(host)
    bad = b'{"schema":9}'
    host.store.put(m["files"]["sponsors"]["url"], bad)
    m["files"]["sponsors"].update(sha256=P.sha256(bad), bytes=len(bad))
    rec = json.loads(host.store.get("releases/v9003.json"))
    rel = P.Release(m["version"], m, {}, rec, [])
    with pytest.raises(P.PublishError, match="sponsors"):
        P.verify_roundtrip(host, rel)


def test_rollback_keeps_the_current_list(host, local):
    from conftest import write_local

    (local / "sponsors.json").write_bytes(sponsors_doc("Anna"))
    run(host, "publish", "--src", str(local))
    write_local(local, tag="b")
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna", "Bob"))
    run(host, "publish", "--src", str(local))
    now = manifest(host)["files"]["sponsors"]
    run(host, "rollback")
    m = manifest(host)
    assert m["version"] == 9005 and m["files"]["sponsors"] == now


def test_rollback_ignores_a_list_only_difference(host, local):
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna"))
    run(host, "publish", "--src", str(local))
    (local / "sponsors.json").write_bytes(sponsors_doc("Anna", "Bob"))
    run(host, "publish", "--src", str(local))
    with pytest.raises(P.PublishError, match="no older release"):
        run(host, "rollback")
