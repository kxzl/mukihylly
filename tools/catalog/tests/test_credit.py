import json
import sys
from pathlib import Path

import pytest
from conftest import errors, write_mug

from muki import build, credit

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "live"))
from photographers import NOBODY, write  # noqa: E402

REPO = Path(__file__).resolve().parents[3]


@pytest.mark.parametrize("name", ["", "Test Person", "Åse Ø. Nordmann", "테스트", "x" * 60, "<b>**Test**</b>", "@test"])
def test_a_plain_name_passes(name):
    assert credit.problem(name) is None


@pytest.mark.parametrize("name", [
    "x" * 61, "two\nlines", "tab\there", "bell\x07", "a\u202eb", "a\u200fb", "a\u2066b", "a\u061cb", "a\u200bb",
    "a\u2028b", "a\ud800b", " lead", "trail ", " ", "http://x.invalid", "see www.test", "test.example.com",
    "someone@example.invalid", "spam.xyz", "see.example.eu", "\u3164", "a\u2800b", 7, None,
    "\ufe0f", "\u180b", "\u17b4", "\u0301", "\u0301\ufe0f", "...",
])
def test_anything_else_is_refused(name):
    assert credit.problem(name)


def test_the_build_ships_the_credit_and_refuses_a_bad_one(root):
    write_mug(root, "vd-x-credit", photo_credit="Test Person")
    write_mug(root, "vd-x-nameless", photo_credit="")
    mugs = {m["id"]: m for m in json.loads(build.build(root).files["catalog.v1.json"])["mugs"]}
    assert mugs["vd-x-credit"]["photo_credit"] == "Test Person"
    assert mugs["vd-x-nameless"]["photo_credit"] == ""
    assert "photo_credit" not in mugs["vd-1994-lamplight"]
    write_mug(root, "vd-x-credit", photo_credit="Test\u202ePerson")
    assert any("direction character" in e for e in errors(root))


def test_the_readme_list(tmp_path):
    catalog, readme = tmp_path / "catalog.json", tmp_path / "README.md"
    readme.write_text((REPO / "README.md").read_text(encoding="utf-8"), encoding="utf-8")
    before = readme.read_text(encoding="utf-8")
    names = ["zed Test", "Åse Test", "[x](y) <!-- @a", "zed Test", ""]
    mugs = [{"id": f"m-{i}", "photo_credit": n} for i, n in enumerate(names)] + [{"id": "m-none"}]
    catalog.write_text(json.dumps({"mugs": mugs}), encoding="utf-8")
    write(catalog, readme)
    text = readme.read_text(encoding="utf-8")
    block = text.split("<!-- photographers:start -->\n")[1].split("\n<!-- photographers:end -->")[0]
    assert block == ("- &#91;x&#93;&#40;y&#41; &#60;&#33;&#45;&#45; &#64;a\n- zed Test\n- Åse Test")
    catalog.write_text(json.dumps({"mugs": []}), encoding="utf-8")
    write(catalog, readme)
    assert NOBODY in before and readme.read_text(encoding="utf-8") == before
    catalog.write_text(json.dumps({"mugs": [{"id": "m-1", "photo_credit": "a\nb"}]}), encoding="utf-8")
    with pytest.raises(SystemExit, match="m-1"):
        write(catalog, readme)
    assert readme.read_text(encoding="utf-8") == before
