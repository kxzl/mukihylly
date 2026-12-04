import subprocess
import sys

from muki import cli

from conftest import REPO


def test_check_on_repo_examples_passes(capsys):
    assert cli.main(["--root", str(REPO), "check"]) == 0
    assert "OK: 3 mug(s)" in capsys.readouterr().out


def test_check_fails_with_exit_1(root, capsys):
    (root / "mugs" / "vd-1994-lamplight.yaml").write_text("id: x\n")
    assert cli.main(["--root", str(root), "check"]) == 1
    assert "error:" in capsys.readouterr().err


def test_build_cli_writes_dist(root, capsys):
    assert cli.main(["--root", str(root), "build"]) == 0
    assert (root / "dist" / "manifest.json").exists()
    assert "built version 1" in capsys.readouterr().out


def test_build_cli_failure_writes_nothing(root):
    (root / "mugs" / "vd-1994-lamplight.yaml").write_text("id: x\n")
    assert cli.main(["--root", str(root), "build"]) == 1
    assert not (root / "dist").exists()


def test_new_scaffolds_valid_file_with_suggested_id(root, capsys):
    assert cli.main(["--root", str(root), "new", "Åpen Ålesund", "2020", "--series", "night-garden"]) == 0
    path = root / "mugs" / "ng-2020-apen-alesund.yaml"
    assert path.exists()
    assert cli.main(["--root", str(root), "check"]) == 0


def test_new_refuses_overwrite_unknown_series_and_bad_id(root, capsys):
    args = ["--root", str(root), "new", "Cup", "2001", "--series", "night-garden"]
    assert cli.main(args) == 0
    assert cli.main(args + ["--id", "ng-2001-cup"]) == 2  # exists
    assert cli.main(["--root", str(root), "new", "Cup", "2001", "--series", "nope"]) == 2
    assert cli.main([*args, "--id", "Bad Id"]) == 2


def test_new_second_same_name_gets_suffix(root):
    args = ["--root", str(root), "new", "Cup", "2001", "--series", "night-garden"]
    assert cli.main(args) == 0 and cli.main(args) == 0
    assert (root / "mugs" / "ng-2001-cup-2.yaml").exists()


def test_isolated_module_run():
    # the documented way to run it: python -I -m muki, from the tool folder
    r = subprocess.run(
        [sys.executable, "-I", "-m", "muki", "--root", str(REPO), "check"],
        capture_output=True, text=True, cwd=REPO,
    )
    assert r.returncode == 0, r.stderr
    assert r.stdout.startswith("OK:")
