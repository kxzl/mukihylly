#!/usr/bin/env bash
# Build the Google Play bundle (AAB) with the release defines.
#
#   tools/release/build_aab.sh                 version from pubspec.yaml (versionName+versionCode)
#   tools/release/build_aab.sh 0.2.1 2026      versionName 0.2.1, versionCode 2026
#   tools/release/build_aab.sh --allow-debug-signing   build without a key (proof build, Play rejects it)
#
# Google Play wants a higher versionCode for every upload, so raise the number after "+" in
# pubspec.yaml (or pass it) before each upload. The bundle is signed with the upload key from
# android/key.properties (tools/release/make_upload_key.sh makes it). Without that file the
# script stops, unless --allow-debug-signing is given.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CATALOG_URL="${CATALOG_URL:-https://pub-994b1d3903304ab98c3edb280b77effa.r2.dev/manifest.json}"

allow_debug=0
args=()
for a in "$@"; do
  case "$a" in
    --allow-debug-signing) allow_debug=1 ;;
    *) args+=("$a") ;;
  esac
done

version_line="$(sed -n 's/^version: *//p' "$ROOT/pubspec.yaml" | head -1)"
name="${args[0]:-${version_line%%+*}}"
code="${args[1]:-${version_line##*+}}"
case "$code" in ''|*[!0-9]*) echo "versionCode must be a whole number, got '$code'" >&2; exit 2 ;; esac

if [ ! -f "$ROOT/android/key.properties" ]; then
  if [ "$allow_debug" != 1 ]; then
    echo "android/key.properties is missing: run tools/release/make_upload_key.sh first," >&2
    echo "or pass --allow-debug-signing for a bundle that Google Play will reject." >&2
    exit 1
  fi
  echo "WARNING: no android/key.properties, signing with the debug key (not uploadable)." >&2
fi

# Release defines. MUKI_LIVE_SEG=true: the live camera cuts the mug out before it matches, which is
# what the owner tested on a phone (docs/SPEC.md, section 4, Camera). MUKI_DIAGNOSTICS is for test
# builds only and is never passed here. TIPS stays off (no money in v1).
# MUKI_SPONSORS=false: Play's payments policy; a similar open source app was rejected over a sponsor link.
cd "$ROOT"
flutter build appbundle --release \
  --build-name "$name" --build-number "$code" \
  --dart-define=CATALOG_URL="$CATALOG_URL" \
  --dart-define=MUKI_LIVE_SEG=true \
  --dart-define=MUKI_SPONSORS=false

aab="$ROOT/build/app/outputs/bundle/release/app-release.aab"
echo "versionName $name, versionCode $code"
ls -l "$aab"
