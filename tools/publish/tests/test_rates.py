import json
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import publish as P  # noqa: E402
import rates as R  # noqa: E402
from conftest import write_local  # noqa: E402

SAMPLE = Path(__file__).parent / "data" / "eurofxref-daily.xml"


def test_parse_sample():
    assert R.parse_ecb(SAMPLE.read_bytes()) == {"NOK": 11.4837, "SEK": 11.0512, "updated": "2026-12-19"}


def test_parse_rejects_missing_currency():
    xml = SAMPLE.read_text().replace("currency='NOK'", "currency='XXX'")
    with pytest.raises(R.RatesError, match="no NOK"):
        R.parse_ecb(xml.encode())


@pytest.mark.parametrize("bad", ["0", "-11.5", "100", "3", "nan", "abc"])
def test_parse_rejects_insane_rate(bad):
    xml = SAMPLE.read_text().replace("rate='11.4837'", f"rate='{bad}'")
    with pytest.raises(R.RatesError):
        R.parse_ecb(xml.encode())


def test_parse_rejects_garbage():
    with pytest.raises(R.RatesError):
        R.parse_ecb(b"<html>")
    with pytest.raises(R.RatesError, match="dated"):
        R.parse_ecb(b"<Envelope xmlns='http://www.ecb.int/vocabulary/2002-08-01/eurofxref'/>")


def test_dry_run_changes_nothing(local, capsys):
    before = {p.name: p.read_bytes() for p in local.iterdir() if p.is_file()}
    assert R.main([str(local / "catalog.json"), "--xml", str(SAMPLE), "--dry-run"]) == 0
    assert {p.name: p.read_bytes() for p in local.iterdir() if p.is_file()} == before
    assert "dry run" in capsys.readouterr().out


def test_writes_rates_and_keeps_manifest_valid(local):
    assert R.main([str(local / "catalog.json"), "--xml", str(SAMPLE)]) == 0
    cat = json.loads((local / "catalog.json").read_bytes())
    assert cat["eur_rates"] == {"NOK": 11.4837, "SEK": 11.0512, "updated": "2026-12-19"}
    assert [m["id"] for m in cat["mugs"]] == ["m-1", "m-2", "m-3"]
    man = json.loads((local / "manifest.json").read_bytes())
    assert man["files"]["catalog"]["sha256"] == P.sha256((local / "catalog.json").read_bytes())


def test_publish_still_accepts_the_folder(tmp_path):
    src = write_local(tmp_path / "src")
    assert R.main([str(src / "catalog.json"), "--xml", str(SAMPLE)]) == 0
    loaded = P.load_local(src, min_age=0)
    assert loaded.catalog["eur_rates"]["NOK"] == 11.4837


def test_replaces_old_rates(local):
    R.main([str(local / "catalog.json"), "--xml", str(SAMPLE)])
    xml = SAMPLE.read_text().replace("11.4837", "11.5000").replace("2026-12-19", "2026-12-22")
    other = local / "later.xml"
    other.write_text(xml)
    R.main([str(local / "catalog.json"), "--xml", str(other)])
    cat = json.loads((local / "catalog.json").read_bytes())
    assert cat["eur_rates"]["NOK"] == 11.5 and cat["eur_rates"]["updated"] == "2026-12-22"


def test_insane_rates_write_nothing(local, capsys):
    bad = local / "bad.xml"
    bad.write_text(SAMPLE.read_text().replace("rate='11.4837'", "rate='99'"))
    before = (local / "catalog.json").read_bytes()
    assert R.main([str(local / "catalog.json"), "--xml", str(bad)]) == 1
    assert (local / "catalog.json").read_bytes() == before
    assert "outside 50%" in capsys.readouterr().err


def test_not_a_catalog(tmp_path, capsys):
    p = tmp_path / "x.json"
    p.write_text("[]")
    assert R.main([str(p), "--xml", str(SAMPLE)]) == 1


def test_built_in_matches_the_app():
    dart = (Path(__file__).resolve().parents[3] / "lib" / "models" / "eur_rates.dart").read_text()
    for code, rate in R.BUILT_IN.items():
        assert f"'{code}': {rate}," in dart
