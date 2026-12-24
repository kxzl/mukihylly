"""Translated names: source yaml -> built catalog, and the side files in i18n/."""
import json
import sys
from pathlib import Path

import pytest
import yaml

from muki import build

from conftest import REPO, TODAY, errors, write_mug

I18N = REPO / "i18n"
sys.path.insert(0, str(I18N))
import apply_i18n  # noqa: E402


def test_names_flow_into_the_built_catalog(root):
    write_mug(root, "vd-x-i18n", name="Lantern", name_nb="Lykt", name_fi="Lyhty", name_sv="Lykta")
    assert errors(root) == []
    cat = json.loads(build.build(root, today=TODAY).files["catalog.v1.json"])
    mug = next(m for m in cat["mugs"] if m["id"] == "vd-x-i18n")
    assert (mug["name_nb"], mug["name_fi"], mug["name_sv"]) == ("Lykt", "Lyhty", "Lykta")
    plain = next(m for m in cat["mugs"] if m["id"] != "vd-x-i18n")
    assert not any(k.startswith("name_") for k in plain)


def test_series_names_flow_into_catalog_and_mugs(root):
    s = yaml.safe_load((root / "series.yaml").read_text(encoding="utf-8"))
    s["series"][0]["name_nb"] = "Dalens dager"
    (root / "series.yaml").write_text(yaml.safe_dump(s, allow_unicode=True, sort_keys=False), encoding="utf-8")
    assert errors(root) == []
    cat = json.loads(build.build(root, today=TODAY).files["catalog.v1.json"])
    assert cat["series"][0]["name_nb"] == "Dalens dager"
    first = [m for m in cat["mugs"] if m["series_id"] == s["series"][0]["key"]]
    assert first and all(m["series_nb"] == "Dalens dager" for m in first)


def test_url_in_translated_name_is_refused(root):
    write_mug(root, "vd-x-bad", name_sv="see https://example.org")
    assert any("vd-x-bad.yaml" in e for e in errors(root))


def test_side_files_have_the_same_shape():
    data = {c: apply_i18n.load(c) for c in apply_i18n.CODES}
    ids = [set(d["mugs"]) for d in data.values()]
    assert ids[0] == ids[1] == ids[2]
    assert len({tuple(d["series"]) for d in data.values()}) == 1
    for code, d in data.items():
        assert d["language"] == code
        for mug_id, row in d["mugs"].items():
            assert row["source"] in ("official", "translated", "unchanged", "verified", "verified-medium"), (code, mug_id)
            if row["source"] == "unchanged":
                assert "name" not in row, (code, mug_id)
            else:
                assert row["name"].strip() and row["name"] != row["en"], (code, mug_id)


def test_apply_is_idempotent_and_sets_fields():
    cat = {"mugs": [{"id": "m-1", "name": "Green", "series": "First colours"},
                    {"id": "m-43", "name": "Siesta", "series": "Summer mugs"}]}
    lines, _ = apply_i18n.apply(cat)  # ok is False: the side files hold rows for mugs this tiny catalog lacks
    assert len(lines) == 4  # one per language, one for joints.json
    assert cat["mugs"][0]["name_sv"] == "Grön" and cat["mugs"][0]["series_fi"] == "Ensimmäiset värit"
    assert not any(k.startswith("name_") for k in cat["mugs"][1])  # unchanged: English shown
    again = json.loads(json.dumps(cat))
    apply_i18n.apply(again)
    assert again == cat


def test_letter_mugs_go_in_the_abc_series():
    cat = {"mugs": [{"id": "o-abc-a", "name": "ABC A 0.4 L", "series": "Other cups"},
                    {"id": "o-beach-day", "name": "Beach Day", "series": "Other cups"}]}
    apply_i18n.apply(cat)
    letter, other = cat["mugs"]
    assert (letter["series"], letter["series_nb"]) == ("ABC letter mugs", "ABC-bokstavkrus")
    assert other["series"] == "Other cups"


def test_the_side_joints_file_is_applied():
    cat = {"mugs": [{"id": "m-42", "name": "Winter Bonfire"}]}
    apply_i18n.apply(cat)
    assert "Vinter|leir|bål" in cat["mugs"][0]["name_joints"]


def test_unknown_id_in_a_side_file_fails(tmp_path):
    (tmp_path / "nb.json").write_text(json.dumps({"language": "nb", "series": {}, "mugs": {"zz": {"en": "x", "source": "translated", "name": "y"}}}))
    _, ok = apply_i18n.apply({"mugs": [{"id": "m-1", "name": "Green"}]}, Path(tmp_path), codes=("nb",))
    assert not ok


def test_joints_flow_into_the_built_catalog(root):
    write_mug(root, "vd-x-joint", name="Sailboat", name_nb="Seilbåt (ny)", name_joints=["Sail|boat", "Seil|båt"])
    assert errors(root) == []
    cat = json.loads(build.build(root, today=TODAY).files["catalog.v1.json"])
    mug = next(m for m in cat["mugs"] if m["id"] == "vd-x-joint")
    assert mug["name_joints"] == ["Sail|boat", "Seil|båt"]
    assert not any("name_joints" in m for m in cat["mugs"] if m["id"] != "vd-x-joint")


@pytest.mark.parametrize("entry", ["Sail|boats", "Row|boat", "Sailboat", "S|ailboat", "Sail||boat", "sail|boat"])
def test_a_joint_that_does_not_spell_a_word_is_refused(root, entry):
    write_mug(root, "vd-x-joint", name="Sailboat", name_joints=[entry])
    assert any("vd-x-joint.yaml" in e and "joint" in e for e in errors(root))


def test_apply_joints_sets_them_on_every_mug_with_the_word(tmp_path):
    cat = {"mugs": [{"id": "a", "name": "Big Sailboat"}, {"id": "b", "name": "Boat", "name_nb": "Seil-Sjøhus"},
                    {"id": "c", "name": "Kettle", "name_joints": ["Ket|tle"]}]}
    line, ok = apply_i18n.apply_joints(cat, ["Sail|boat", "Sjø|hus"])
    assert ok, line
    assert [m.get("name_joints") for m in cat["mugs"]] == [["Sail|boat"], ["Sjø|hus"], None]
    again = json.loads(json.dumps(cat))
    apply_i18n.apply_joints(again, ["Sail|boat", "Sjø|hus"])
    assert again == cat
    line, ok = apply_i18n.apply_joints(cat, ["Row|boat"])
    assert not ok and "Row|boat" in line
