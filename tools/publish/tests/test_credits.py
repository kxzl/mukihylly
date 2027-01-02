import json
import struct

import pytest
from conftest import make_pack, run, write_local

import publish as P


def set_credits(d, credits):
    """Sets (or, for None, removes) `photo_credit` of mugs in a finished local folder."""
    cat = json.loads((d / "catalog.json").read_bytes())
    for m in cat["mugs"]:
        if m["id"] in credits:
            m.pop("photo_credit", None)
            if credits[m["id"]] is not None:
                m["photo_credit"] = credits[m["id"]]
    cb = json.dumps(cat, indent=1).encode()
    (d / "catalog.json").write_bytes(cb)
    man = json.loads((d / "manifest.json").read_text())
    man["files"]["catalog"]["sha256"] = P.sha256(cb)
    (d / "manifest.json").write_text(json.dumps(man))
    return d


def with_credit(d, value):
    """A finished local folder whose first mug has `photo_credit`."""
    write_local(d)
    cat = json.loads((d / "catalog.json").read_bytes())
    cat["mugs"][0]["photo_credit"] = value
    cb = json.dumps(cat, indent=1).encode()
    (d / "catalog.json").write_bytes(cb)
    man = json.loads((d / "manifest.json").read_text())
    man["files"]["catalog"]["sha256"] = P.sha256(cb)
    (d / "manifest.json").write_text(json.dumps(man))
    return d


def live_pack(host):
    m = host.manifest()
    return host.store.get(m["files"]["images"]["url"]), m["files"]["images"]["version"]


def credits_in(pack):
    return {e["name"]: e["credit"] for e in P.read_pack_names(pack) if "credit" in e}


def test_a_name_is_published_as_it_is(tmp_path):
    local = P.load_local(with_credit(tmp_path, "Test Person"), min_age=0)
    assert local.catalog["mugs"][0]["photo_credit"] == "Test Person"


@pytest.mark.parametrize("value", ["a\u202eb", "two\nlines", "x" * 61, "www.example.com", None])
def test_a_bad_name_stops_the_publish(tmp_path, value):
    with pytest.raises(P.PublishError, match="m-1: photo_credit"):
        P.load_local(with_credit(tmp_path, value), min_age=0)


def test_a_removed_picture_takes_the_name_with_it(tmp_path):
    local = P.load_local(with_credit(tmp_path, "Test Person"), min_age=0)
    cat, _, dropped = P.strip_banned(local.catalog, local.pack, [{"id": "m-1", "image": "m-1.webp"}])
    assert dropped == ["m-1.webp"]
    assert cat["mugs"][0] == {"id": "m-1", "name": "Mug m-1"}


def test_the_published_pack_carries_the_name_with_its_picture(tmp_path, host):
    d = write_local(tmp_path / "local")
    set_credits(d, {"m-1": "Åse Test", "m-2": ""})
    plain = (d / "images.pack").read_bytes()
    run(host, "publish", "--src", str(d))
    pack, version = live_pack(host)
    assert credits_in(pack) == {"m-1.webp": "Åse Test", "m-2.webp": ""}
    # Only the key is new: every picture and every other field is the same, so older apps read it as before.
    assert P.pack_hashes(pack) == P.pack_hashes(plain)
    assert [{k: v for k, v in e.items() if k != "credit"} for e in P.read_pack_names(pack)] == P.read_pack_names(plain)
    assert (d / "images.pack").read_bytes() == plain

    # A changed or removed name is a new pack, with a version the phone takes as an update.
    set_credits(d, {"m-1": "New Name", "m-2": None})
    run(host, "publish", "--src", str(d), "--credit-ok", "m-1")
    pack, newer = live_pack(host)
    assert credits_in(pack) == {"m-1.webp": "New Name"} and newer > version

    # The older name is not the live one: it does not come back.
    run(host, "rollback")
    assert credits_in(live_pack(host)[0]) == {"m-1.webp": "", "m-2.webp": ""}


def test_a_catalog_with_no_names_leaves_the_pack_as_it_is(tmp_path):
    d = write_local(tmp_path)
    assert P.load_local(d, min_age=0).pack == (d / "images.pack").read_bytes()


def test_a_name_left_in_a_pack_goes_when_the_catalog_has_none(tmp_path):
    mugs = [{"id": "m-1", "image": "m-1.webp"}]
    stamped = P.stamp_credits(make_pack({"m-1.webp": b"x"}), [{**mugs[0], "photo_credit": "Test Person"}])
    assert credits_in(stamped) == {"m-1.webp": "Test Person"}
    assert credits_in(P.stamp_credits(stamped, mugs)) == {}


def test_a_name_on_a_picture_that_is_not_a_cut_out_stops_the_publish():
    h = json.dumps({"entries": [{"name": "m-1.webp", "offset": 0, "length": 1}]}).encode()
    pack = b"MKHP" + struct.pack(">I", len(h)) + h + b"x"
    with pytest.raises(P.PublishError, match="not a cut-out"):
        P.stamp_credits(pack, [{"id": "m-1", "image": "m-1.webp", "photo_credit": ""}])


def test_two_mugs_with_one_picture_agree_on_the_name():
    mugs = [{"id": "m-1", "image": "a.webp", "photo_credit": "Test Person"}, {"id": "m-2", "image": "a.webp"}]
    with pytest.raises(P.PublishError, match="share the picture a.webp"):
        P.stamp_credits(make_pack({"a.webp": b"x"}), mugs)


def test_a_takedown_keeps_the_other_names(tmp_path, host):
    d = write_local(tmp_path / "local")
    set_credits(d, {"m-1": "Test Person", "m-2": "Other Person"})
    run(host, "publish", "--src", str(d))
    run(host, "takedown", "m-1", "--src", str(d))
    assert credits_in(live_pack(host)[0]) == {"m-2.webp": "Other Person"}


def live_credits(host):
    m = host.manifest()
    cat = json.loads(host.store.get(m["files"]["catalog"]["url"]))
    return {x["id"]: x["photo_credit"] for x in cat["mugs"] if "photo_credit" in x}


def test_a_rollback_does_not_bring_back_a_withdrawn_name(tmp_path, host):
    d = write_local(tmp_path / "local")
    set_credits(d, {"m-1": "Test Person", "m-2": "Other Person"})
    run(host, "publish", "--src", str(d))
    set_credits(d, {"m-1": ""})
    run(host, "publish", "--src", str(d))
    run(host, "rollback")
    assert live_credits(host) == {"m-1": "", "m-2": "Other Person"}
    assert credits_in(live_pack(host)[0]) == {"m-1.webp": "", "m-2.webp": "Other Person"}


def test_a_rollback_with_an_unreadable_live_catalog_has_no_names(tmp_path, host):
    d = write_local(tmp_path / "local")
    set_credits(d, {"m-1": "Test Person"})
    run(host, "publish", "--src", str(d))
    set_credits(d, {"m-2": "Other Person"})
    run(host, "publish", "--src", str(d), "--credit-ok", "m-2")
    host.store.put(host.manifest()["files"]["catalog"]["url"], b"damaged")
    run(host, "rollback")
    assert live_credits(host) == {"m-1": ""}
    assert credits_in(live_pack(host)[0]) == {"m-1.webp": ""}


def test_a_blanked_name_blanks_every_mug_of_its_picture():
    cat = {"mugs": [{"id": i, "image": "a.webp", "photo_credit": "Test Person"} for i in ("m-1", "m-2")]}
    live = {"mugs": [cat["mugs"][0], {"id": "m-2", "image": "a.webp"}]}
    new, blanked = P.withdraw_names(cat, live)
    assert blanked == ["m-1", "m-2"] and [m["photo_credit"] for m in new["mugs"]] == ["", ""]


def published(tmp_path, host, credits):
    d = write_local(tmp_path / "local")
    set_credits(d, credits)
    run(host, "publish", "--src", str(d))
    return d


@pytest.mark.parametrize("before, after", [(None, "Test Person"), (None, ""), ("", "Test Person"), ("A Test", "B Test")])
def test_a_name_that_comes_to_an_unchanged_picture_stops_the_publish(tmp_path, host, before, after):
    d = published(tmp_path, host, {"m-1": before})
    set_credits(d, {"m-1": after})
    live = host.manifest()
    for extra in ([], ["--dry-run"], ["--credit-ok", "m-2"]):
        with pytest.raises(P.PublishError, match="(?s)m-1: photo_credit is new.*--credit-ok"):
            run(host, "publish", "--src", str(d), *extra)
    assert host.manifest() == live
    run(host, "publish", "--src", str(d), "--credit-ok", "m-1")
    assert live_credits(host) == {"m-1": after}


@pytest.mark.parametrize("name", ["Test Person", ""])
def test_a_name_left_on_another_picture_stops_the_publish(tmp_path, host, name):
    d = published(tmp_path, host, {"m-1": name})
    set_credits(write_local(d, tag="b"), {"m-1": name})
    with pytest.raises(P.PublishError, match="(?s)m-1: the picture changed.*--credit-ok"):
        run(host, "publish", "--src", str(d))
    run(host, "publish", "--src", str(d), "--credit-ok", "m-1")
    assert live_credits(host) == {"m-1": name}


@pytest.mark.parametrize("before, after, tag", [(None, "Test Person", "b"), ("A Test", "B Test", "b"),
                                                ("Test Person", "", "a"), ("Test Person", None, "a")])
def test_a_rightful_change_of_name_needs_no_flag(tmp_path, host, before, after, tag):
    d = published(tmp_path, host, {"m-1": before})
    set_credits(write_local(d, tag=tag), {"m-1": after})
    run(host, "publish", "--src", str(d))
    assert live_credits(host).get("m-1") == after


def test_an_unreadable_live_pack_does_not_let_a_name_through(tmp_path, host):
    d = published(tmp_path, host, {"m-1": "Test Person"})
    host.store.delete(host.manifest()["files"]["images"]["url"])
    with pytest.raises(P.PublishError, match="cannot compare"):
        run(host, "publish", "--src", str(d))


def test_a_name_on_a_mug_with_no_picture_stops_the_publish(tmp_path):
    with pytest.raises(P.PublishError, match="m-1: photo_credit on a mug with no `image`"):
        P.check_credits([{"id": "m-1", "photo_credit": "Test Person"}])


def test_keep_one_removes_a_withdrawn_name_from_the_host(tmp_path, host, capsys):
    """The steps of README.md, "A withdrawn name"."""
    d = published(tmp_path, host, {"m-1": "Test Person"})
    set_credits(d, {"m-1": ""})
    run(host, "publish", "--src", str(d))
    root = host.store.root

    def holding():
        return sorted(k for k in host.store.list("") if b"Test Person" in host.store.get(k))

    held = holding()
    assert len(held) == 2  # the older catalog and pack
    argv = ["--store", f"dir:{root}", "--keep", "1", "publish", "--src", str(d), "--min-age", "0"]
    assert P.main([*argv, "--dry-run"]) == 0
    out = capsys.readouterr().out
    assert all(f"DELETE {k}" in out for k in [*held, "releases/v9003.json"]) and holding() == held
    assert P.main(argv) == 0
    assert holding() == [] and list(host.releases()) == [host.manifest()["version"]]
