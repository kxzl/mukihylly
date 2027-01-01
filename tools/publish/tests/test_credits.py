import json

import pytest
from conftest import write_local

import publish as P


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
