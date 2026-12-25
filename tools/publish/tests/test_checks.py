import json

import pytest

import publish as P
from conftest import run, write_local


@pytest.fixture
def rules(tmp_path, monkeypatch):
    """Empty rule, name and fact files of our own, so the tests do not depend on the shipped ones."""
    for name in ("RULES", "FI_NAMES", "FACTS"):
        monkeypatch.setattr(P, name, tmp_path / f"{name}.json")

    def write(name, data):
        (tmp_path / f"{name}.json").write_text(json.dumps(data))

    return write


def mug(i="m-1", **kw):
    return {"id": i, "name": f"Mug {i}", **kw}


def stops(tmp_path, *mugs):
    with pytest.raises(P.PublishError) as e:
        P.check_facts({"mugs": list(mugs)}, tmp_path)
    return str(e.value)


def test_finnish_name_of_a_new_mug(tmp_path, rules):
    assert "not confirmed (none)" in stops(tmp_path, mug(year=2024))
    rules("FI_NAMES", {"mugs": {"m-1": {"source": "translated"}}})
    assert "translated" in stops(tmp_path, mug(year=2025))
    P.check_facts({"mugs": [mug(year=2023)]}, tmp_path)
    rules("RULES", {"fi_name_accepted": {"m-1": "seen on the box"}})
    P.check_facts({"mugs": [mug(year=2025)]}, tmp_path)


def test_big_mug_in_other_cups(tmp_path, rules):
    m = mug(series="Other cups", size_l=0.4)
    assert "0.4 L mug in Other cups" in stops(tmp_path, m)
    rules("RULES", {"other_cups_allowed": {"m-1": "a tumbler"}})
    P.check_facts({"mugs": [m]}, tmp_path)


@pytest.mark.parametrize("meta", [
    {"stage": {"m-1": "a/snow-mini.png"}},
    {"stage": {"m-1": "a/x.png"}, "stage_url": {"m-1": "https://x.example/Moomin-minimugs-Snow.png"}},
    {"stage": {"m-1": "a/x.png", "m-2": "a/x.png"}},
])
def test_big_mug_with_a_mini_picture(tmp_path, rules, meta):
    (tmp_path / "mapping.json").write_text(json.dumps({"meta": meta}))
    assert "mini file" in stops(tmp_path, mug(size_l=0.3), mug("m-2", size_l=0.012, extra="mini"))


def test_open_question_on_a_visible_field(tmp_path, rules):
    rules("FACTS", {"mugs": {"m-1": {"sure": {"series": "likely", "aliases": "likely"}}}})
    assert "open question on series" in stops(tmp_path, mug(series="X"))
    P.check_facts({"mugs": [mug()]}, tmp_path)  # nothing shown, nothing to stop
    rules("RULES", {"open_questions": [{"id": "m-1", "field": "series", "question": "q", "accepted": "yes"}]})
    P.check_facts({"mugs": [mug(series="X")]}, tmp_path)


def test_notes_stay_local(tmp_path, host):
    d = write_local(tmp_path / "local")
    cat = json.loads((d / "catalog.json").read_text())
    cat["mugs"][0]["notes"] = "private working note"
    cb = json.dumps(cat).encode()
    (d / "catalog.json").write_bytes(cb)
    man = json.loads((d / "manifest.json").read_text())
    man["files"]["catalog"]["sha256"] = P.sha256(cb)
    (d / "manifest.json").write_text(json.dumps(man))
    assert run(host, "publish", "--src", str(d), "--min-age", "0")[0] == 0
    up = json.loads(host.store.get(host.manifest()["files"]["catalog"]["url"]))
    assert all("notes" not in m for m in up["mugs"]) and up["mugs"][0]["id"] == "m-1"
    assert "private working note" in (d / "catalog.json").read_text()
