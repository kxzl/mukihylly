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
    run(host, "publish", "--src", str(d))
    pack, newer = live_pack(host)
    assert credits_in(pack) == {"m-1.webp": "New Name"} and newer > version

    run(host, "rollback")
    assert credits_in(live_pack(host)[0]) == {"m-1.webp": "Åse Test", "m-2.webp": ""}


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
