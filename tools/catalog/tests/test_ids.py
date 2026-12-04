import pytest

from muki import model

from conftest import errors, write_mug


@pytest.mark.parametrize("good", ["vd-1998-lantern", "a", "x1-2-3", "2001-cup"])
def test_good_ids(root, good):
    write_mug(root, good)
    assert errors(root) == []


@pytest.mark.parametrize("bad", ["Vd-1998", "vd_1998", "vd 1998", "-vd", "vd-", "vd--1998", "vdå", ""])
def test_bad_ids_rejected_by_schema(root, bad):
    (root / "mugs" / "bad.yaml").write_text(
        f'id: "{bad}"\nname: X\nintroduced: 2000\nseries: valley-days\nedition: regular\n'
        "photo: {sides: [], credit: own}\nedited: 2026-12-03\n"
    )
    assert any("bad.yaml" in e and "id" in e for e in errors(root))


def test_file_name_must_match_id(root):
    path = write_mug(root, "vd-1999-one")
    path.rename(root / "mugs" / "vd-1999-other.yaml")
    assert any("file name must be vd-1999-one.yaml" in e for e in errors(root))


def test_duplicate_id_in_two_files(root):
    path = write_mug(root, "vd-1999-one")
    (root / "mugs" / "vd-1999-two.yaml").write_text(path.read_text())
    errs = errors(root)
    assert any("vd-1999-two.yaml" in e and "file name must be" in e for e in errs)
    assert any("duplicate id" in e for e in errs)


def test_duplicate_yaml_key_rejected(root):
    (root / "mugs" / "vd-1999-dup.yaml").write_text("id: vd-1999-dup\nid: vd-1999-dup\n")
    assert any("duplicate key" in e for e in errors(root))


def test_non_yaml_file_flagged(root):
    (root / "mugs" / "notes.txt").write_text("hi")
    assert any("only *.yaml" in e for e in errors(root))


def test_dates_stay_strings(root):
    # PyYAML would turn 2026-12-03 into a date object; the loader must not.
    data = model.load_yaml(root / "mugs" / "vd-1994-lamplight.yaml")
    assert data["edited"] == "2026-12-03"
    assert data["value"]["as_of"] == "2026-11"


def test_slugify_folds_nordic_letters():
    assert model.slugify("Åpen Ålesund & Søster!") == "apen-alesund-soster"
    assert model.slugify("Räv, Ö") == "rav-o"


def test_suggest_id_with_prefix_and_collision():
    s = model.Series("valley-days", "Valley Days", "vd")
    assert model.suggest_id("Lantern Valley", 1998, s, set()) == "vd-1998-lantern-valley"
    taken = {"vd-1998-lantern-valley", "vd-1998-lantern-valley-2"}
    assert model.suggest_id("Lantern Valley", 1998, s, taken) == "vd-1998-lantern-valley-3"
    assert model.suggest_id("Lantern", 1998, None, set()) == "1998-lantern"


def test_suggest_id_needs_letters():
    with pytest.raises(model.ModelError):
        model.suggest_id("!!!", 1998, None, set())


def test_parse_series_rules():
    ok = {"series": [{"key": "a", "name": "A", "prefix": "a"}]}
    assert model.parse_series(ok)[0].prefix == "a"
    dup = {"series": [{"key": "a", "name": "A", "prefix": "a"}, {"key": "b", "name": "B", "prefix": "a"}]}
    with pytest.raises(model.ModelError, match="duplicate prefix"):
        model.parse_series(dup)
    with pytest.raises(model.ModelError):
        model.parse_series({"series": [{"key": "A", "name": "A", "prefix": "a"}]})
