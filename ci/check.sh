#!/usr/bin/env bash
# Mukihylly gate. `mp ci` runs the base branch's copy of this file as the test command (moneypenny.yaml, key `test:`)
# in the pull request's checkout.
# Runs without network: the flutter image holds the SDK and the packages of pubspec.lock.
# Not checked here: the APK build (no Android SDK in the image) and the Python tests under tools/ except tools/release.
# GitHub's check.yml runs those when main is pushed there, all but tools/recognition.
# The Node tests of the two catalog services run in neither place.
# Local run: bash ci/check.sh   (needs Flutter 3.50.1 and a filled pub cache)
set -euo pipefail
# The braces make bash read the whole script first: a test that rewrites this file changes nothing.
{
step() { printf '\n== %s (%ss)\n' "$1" "$SECONDS"; }

step "packages"
# The image lists the lock files its packages were fetched for, one sha256 per line. No such file outside the image.
locks=/opt/flutter-pubspec-lock.sha256
if [ -r "$locks" ]; then
  have=$(sha256sum pubspec.lock | cut -d' ' -f1)
  if ! grep -qxF "$have" "$locks"; then
    echo "check: the flutter image has no packages for this pubspec.lock. Build a new image (moneypenny images/flutter) first." >&2
    exit 1
  fi
fi
flutter pub get --offline --enforce-lockfile

step "analyze"
flutter analyze --no-pub

step "texts in four languages"
dart run tools/l10n_strings.dart --check

step "release tool"
python3 -m unittest discover -s tools/release

step "tests"
# -j 2: the pod has 2 CPUs and 4 GiB, but Flutter counts the CPUs of the node and would start far more.
# --reporter: on an Actions runner the default is another format, without the running count that is read below.
log=$(mktemp)
trap 'rm -f "$log"' EXIT
flutter test --no-pub -j 2 --reporter expanded 2>&1 | tee "$log"
# `mp ci` compares the number of passed tests between two runs and reads it from a line `N passed`.
passed=$(grep -aoE '^[0-9:]+ \+[0-9]+' "$log" | tail -n 1 | sed 's/.*+//') || passed=''
[ -n "$passed" ] || { echo "check: flutter test printed no number of passed tests" >&2; exit 1; }
echo "$passed passed"

step "done"
exit 0
}
