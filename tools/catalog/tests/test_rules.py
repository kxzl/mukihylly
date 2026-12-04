"""Validation rules from the plan: years, value, series, drafts, URLs, images, removed ids."""

import pytest

from conftest import TODAY, errors, mug_catalog, write_mug, write_published


def test_examples_are_clean(root):
    assert errors(root) == []


@pytest.mark.parametrize("year", [1990, 2000, TODAY.year, TODAY.year + 1])
def test_introduced_in_range(root, year):
    write_mug(root, "vd-x-ok", introduced=year)
    assert errors(root) == []


@pytest.mark.parametrize("year", [1989, 0, TODAY.year + 2])
def test_introduced_out_of_range(root, year):
    write_mug(root, "vd-x-bad", introduced=year)
    assert any("vd-x-bad.yaml" in e and ("introduced" in e or "minimum" in e or "less than" in e) for e in errors(root))


def test_introduced_must_be_integer(root):
    write_mug(root, "vd-x-bad", introduced="1998")
    assert any("introduced" in e for e in errors(root))


def test_retired_before_introduced(root):
    write_mug(root, "vd-x-bad", introduced=2000, retired=1999)
    assert any("retired 1999 is before introduced 2000" in e for e in errors(root))


def test_retired_equal_or_null_is_fine(root):
    write_mug(root, "vd-x-a", introduced=2000, retired=2000)
    write_mug(root, "vd-x-b", introduced=2000, retired=None)
    assert errors(root) == []


def test_value_low_above_high(root):
    write_mug(root, "vd-x-bad", value={"low": 50, "high": 30, "currency": "EUR", "as_of": "2026-11"})
    assert any("value low 50 is above high 30" in e for e in errors(root))


def test_value_low_equal_high_is_fine(root):
    write_mug(root, "vd-x-ok", value={"low": 30, "high": 30, "currency": "EUR", "as_of": "2026-11"})
    assert errors(root) == []


@pytest.mark.parametrize(
    "value",
    [
        {"low": 30, "high": 50, "currency": "eur", "as_of": "2026-11"},
        {"low": 30, "high": 50, "currency": "EUR", "as_of": "2026-13"},
        {"low": 30, "high": 50, "currency": "EUR"},
        {"low": -10, "high": 50, "currency": "EUR", "as_of": "2026-11"},
    ],
)
def test_value_shape(root, value):
    write_mug(root, "vd-x-bad", value=value)
    assert any("vd-x-bad.yaml" in e for e in errors(root))


def test_value_not_in_steps_of_ten_warns_only(root):
    from muki import check

    write_mug(root, "vd-x-w", value={"low": 25, "high": 45, "currency": "EUR", "as_of": "2026-11"})
    rep = check.run(root, today=TODAY)
    assert rep.ok and any("steps of 10" in w for w in rep.warnings)


def test_series_key_must_exist(root):
    write_mug(root, "vd-x-bad", series="no-such-series")
    assert any("series 'no-such-series' is not in series.yaml" in e for e in errors(root))


def test_draft_fields_must_be_empty(root):
    write_mug(root, "vd-x-bad", draft_fields=["series", "season"])
    assert any("draft_fields not empty (series, season)" in e for e in errors(root))


@pytest.mark.parametrize(
    "field,value",
    [
        ("name", "See http://example.org"),
        ("name", "See https://example.org"),
        ("name", "www.example.org cup"),
        ("aliases", ["https://example.org"]),
        ("designer", "http://example.org"),
        ("source_note", "http://example.org/page"),
    ],
)
def test_no_urls_in_text_fields(root, field, value):
    write_mug(root, "vd-x-bad", **{field: value})
    assert any("vd-x-bad.yaml" in e and ("URL" in e or "http" in e) for e in errors(root))


def test_https_source_note_is_allowed(root):
    write_mug(root, "vd-x-ok", source_note="checked on https://example.org/page")
    assert errors(root) == []


def test_unknown_field_rejected(root):
    write_mug(root, "vd-x-bad", colour="blue")
    assert any("colour" in e for e in errors(root))


@pytest.mark.parametrize("edited", ["2026-13-40", "2027-01-01"])
def test_edited_must_be_real_and_not_future(root, edited):
    write_mug(root, "vd-x-bad", edited=edited)
    assert any("edited" in e for e in errors(root))


def test_listed_side_needs_processed_image(root):
    write_mug(root, "vd-x-img", photo={"sides": ["a", "b"], "credit": "own"})
    errs = errors(root)
    assert len([e for e in errs if "does not exist" in e]) == 2
    proc = root / "build" / "processed"
    proc.mkdir(parents=True)
    (proc / "vd-x-img-a.webp").write_bytes(b"x")
    (proc / "vd-x-img-b.webp").write_bytes(b"x")
    assert errors(root) == []


def test_empty_sides_means_no_image_needed(root):
    assert errors(root) == []


# removed-id check

def test_published_id_must_not_disappear(root):
    write_published(root, mug_catalog("vd-1994-lamplight", "vd-1900-gone"))
    errs = errors(root)
    assert any("published id 'vd-1900-gone'" in e for e in errs)


def test_present_published_ids_pass(root):
    write_published(root, mug_catalog("vd-1994-lamplight", "wl-2016-snowlantern"))
    assert errors(root) == []


def test_merged_id_kept_with_replaced_by_passes(root):
    write_published(root, mug_catalog("vd-1994-lamplight", "vd-1994-old-dup"))
    write_mug(root, "vd-1994-old-dup", replaced_by="vd-1994-lamplight")
    assert errors(root) == []


def test_replaced_id_already_in_published_replaced_map_must_stay(root):
    write_published(root, mug_catalog("vd-1994-lamplight", replaced={"vd-1994-old-dup": "vd-1994-lamplight"}))
    assert any("'vd-1994-old-dup'" in e for e in errors(root))
    write_mug(root, "vd-1994-old-dup", replaced_by="vd-1994-lamplight")
    assert errors(root) == []


def test_replaced_by_must_name_live_id(root):
    write_mug(root, "vd-x-a", replaced_by="does-not-exist")
    assert any("is not a mug id" in e for e in errors(root))
    write_mug(root, "vd-x-a", replaced_by="vd-x-a")
    assert any("points to itself" in e for e in errors(root))
    write_mug(root, "vd-x-a", replaced_by="vd-x-b")
    write_mug(root, "vd-x-b", replaced_by="vd-1994-lamplight")
    assert any("is itself replaced" in e for e in errors(root))


def test_published_catalog_missing_or_tampered(root):
    write_published(root, mug_catalog("vd-1994-lamplight"))
    (root / "published" / "catalog.json").write_text("{}")
    assert any("does not match the sha256" in e for e in errors(root))
    (root / "published" / "catalog.json").unlink()
    assert any("published/catalog.json is missing" in e for e in errors(root))


def test_series_file_problems_reported(root):
    (root / "series.yaml").write_text("series: [{key: a, name: A}]\n")
    assert any(e.startswith("series.yaml:") for e in errors(root))
