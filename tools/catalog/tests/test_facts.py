"""live/apply_facts.py: checked corrections on the hand-kept catalog.json. Invented names only."""
import copy
import json
import sys

from conftest import REPO

sys.path.insert(0, str(REPO / "live"))
import apply_facts  # noqa: E402


def catalog():
    return {"mugs": [{"id": "vd-x", "name": "Lantern", "year": 2000, "retired": 2001, "series": "Valley Days"}]}


FACT = {"vd-x": {"set": {"year": 1999, "retired": None, "size_l": 0.3}, "was": {"year": 2000, "retired": 2001}}}


def test_sets_adds_and_removes_and_is_idempotent():
    cat = catalog()
    lines, problems = apply_facts.apply(cat, FACT)
    assert problems == [] and len(lines) == 3
    assert cat["mugs"][0] == {"id": "vd-x", "name": "Lantern", "year": 1999, "size_l": 0.3, "series": "Valley Days"}
    assert apply_facts.apply(cat, FACT) == ([], [])


def test_a_changed_value_or_missing_mug_stops_everything():
    for bad in ({"year": 1998}, {"id": "vd-y"}):
        cat = catalog()
        cat["mugs"][0].update(bad)
        before = copy.deepcopy(cat)
        lines, problems = apply_facts.apply(cat, FACT)
        assert lines == [] and len(problems) == 1 and cat == before


def test_an_id_can_never_be_changed():
    lines, problems = apply_facts.apply(catalog(), {"vd-x": {"set": {"id": "vd-z"}, "was": {"id": "vd-x"}}})
    assert lines == [] and problems


def test_cli_writes_only_without_dry_run(tmp_path, monkeypatch):
    path, facts = tmp_path / "catalog.json", tmp_path / "facts.json"
    path.write_text(json.dumps(catalog()), encoding="utf-8")
    facts.write_text(json.dumps({"mugs": FACT}), encoding="utf-8")
    monkeypatch.setattr(apply_facts, "FACTS", facts)
    assert apply_facts.main([str(path), "--dry-run"]) == 0
    assert json.loads(path.read_text(encoding="utf-8")) == catalog()
    assert apply_facts.main([str(path)]) == 0
    assert json.loads(path.read_text(encoding="utf-8"))["mugs"][0]["year"] == 1999


def test_the_shipped_facts_are_well_formed():
    facts = json.loads(apply_facts.FACTS.read_text(encoding="utf-8"))["mugs"]
    for mug_id, fact in facts.items():
        assert set(fact["set"]) == set(fact["was"]) == set(fact["sure"]), mug_id
        assert set(fact["set"]) <= set(apply_facts.FIELDS), mug_id
        assert set(fact["sure"].values()) <= {"certain", "likely"}, mug_id
        assert fact["sources"] and all(s.startswith("https://") for s in fact["sources"]), mug_id
