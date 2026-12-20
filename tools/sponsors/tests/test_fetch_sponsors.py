import json

import pytest

import fetch_sponsors as F


def reply(nodes, listing=True, has_next=False, cursor=None):
    return json.dumps({"data": {"user": {"hasSponsorsListing": listing, "sponsorshipsAsMaintainer": {
        "pageInfo": {"hasNextPage": has_next, "endCursor": cursor}, "nodes": nodes}}}})


def ent(login, name=None):
    return {"sponsorEntity": {"__typename": "User", "login": login, "name": name}}


def test_public_sponsors_use_display_name_then_login():
    gh = lambda args: reply([ent("anna", "Anna Berg"), ent("bob", None), ent("cy", "  ")])
    got, listing = F.fetch_github(gh)
    assert listing and got == [
        {"name": "Anna Berg", "login": "anna"}, {"name": "bob", "login": "bob"}, {"name": "cy", "login": "cy"}]


def test_query_never_asks_for_private_sponsors():
    seen = []
    F.fetch_github(lambda args: seen.append(args) or reply([]))
    assert "includePrivate: false" in " ".join(seen[0]) and "privacyLevel" not in " ".join(seen[0])


def test_empty_and_not_enabled(tmp_path, capsys):
    out = tmp_path / "s.json"
    rc = F.main(["--out", str(out)], gh=lambda a: reply([], listing=False), today="2026-12-20")
    assert rc == 0
    assert json.loads(out.read_text()) == {"schema": 1, "updated": "2026-12-20", "sponsors": []}
    assert "not live yet" in capsys.readouterr().err


def test_pages_are_followed():
    pages = [reply([ent("a", "A")], has_next=True, cursor="c1"), reply([ent("b", "B")])]
    calls = []

    def gh(args):
        calls.append(args)
        return pages[len(calls) - 1]

    got, _ = F.fetch_github(gh)
    assert [s["name"] for s in got] == ["A", "B"] and "after=c1" in calls[1]


def test_graphql_error_and_missing_user_fail():
    with pytest.raises(F.SponsorsError, match="boom"):
        F.fetch_github(lambda a: json.dumps({"errors": [{"message": "boom"}]}))
    with pytest.raises(F.SponsorsError, match="no user"):
        F.fetch_github(lambda a: json.dumps({"data": {"user": None}}))
    with pytest.raises(F.SponsorsError, match="not JSON"):
        F.fetch_github(lambda a: "<html>")


def test_clean_name_strips_controls_and_caps_length():
    assert F.clean_name("  A\n\tB\u202e  ") == "A B"
    assert len(F.clean_name("x" * 200)) == F.MAX_NAME
    assert F.clean_name(None) == "" and F.clean_name(5) == ""


def test_manual_names_merge_sorted_without_repeats(tmp_path):
    f = tmp_path / "names.txt"
    f.write_text("# one-time supporters\nZed\n\nanna berg  # ko-fi\n")
    got = F.merge([{"name": "Anna Berg", "login": "anna"}], F.read_manual(f))
    assert [s["name"] for s in got] == ["Anna Berg", "Zed"]


def test_updated_only_moves_when_the_list_changes():
    items = [{"name": "A", "login": "a"}]
    first = F.build(items, None, "2026-12-20")
    assert F.build(items, first, "2027-01-05")["updated"] == "2026-12-20"
    assert F.build(items + [{"name": "B", "login": None}], first, "2027-01-05")["updated"] == "2027-01-05"
    assert "login" not in F.build([{"name": "B", "login": None}], None, "x")["sponsors"][0]


def test_readme_section_filled_and_refilled(tmp_path):
    readme = tmp_path / "README.md"
    readme.write_text(f"intro\n\n## Thank you, sponsors\n\n{F.START}\nold\n{F.END}\n\nafter\n")
    doc = {"schema": 1, "updated": "x", "sponsors": [{"name": "Anna *B*"}]}
    src = tmp_path / "s.json"
    src.write_text(json.dumps(doc))
    assert F.main(["--input", str(src), "--readme", str(readme)]) == 0
    text = readme.read_text()
    assert "- Anna \\*B\\*" in text and "old" not in text and text.endswith("after\n") and "intro" in text
    assert F.SPONSOR_URL in text
    F.main(["--input", str(src), "--readme", str(readme)])
    assert readme.read_text() == text  # the same twice


def test_readme_empty_state(tmp_path):
    out = F.fill_readme(f"{F.START}\n{F.END}", {"sponsors": []})
    assert F.EMPTY_TEXT in out


def test_readme_without_markers_is_an_error(tmp_path):
    with pytest.raises(F.SponsorsError, match="needs"):
        F.fill_readme("no markers", {"sponsors": []})


def test_failed_fetch_writes_nothing(tmp_path, capsys):
    out = tmp_path / "s.json"
    rc = F.main(["--out", str(out)], gh=lambda a: (_ for _ in ()).throw(F.SponsorsError("gh failed: x")))
    assert rc == 1 and not out.exists()


def test_the_repo_readme_has_the_markers():
    from pathlib import Path

    readme = Path(__file__).resolve().parents[3] / "README.md"
    text = readme.read_text(encoding="utf-8")
    assert F.fill_readme(text, {"sponsors": []}).count(F.START) == 1
