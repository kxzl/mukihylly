#!/usr/bin/env bash
# Make the Google Play phone screenshots (1080 x 1920 JPEG) in English and Norwegian.
#
#   tools/store-art/screenshots.sh [OUT]      default: preview-shots/store
#
# The pictures are of the Play build (no sponsor page). Run it again whenever a screen changes. Needs macOS (`sips`). FLUTTER names another flutter.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
out=${1:-$root/preview-shots/store}
mkdir -p "$out"
out=$(cd "$out" && pwd)
cd "$root"
for lang in en nb; do
  STORE_SHOTS="$out" STORE_LANG=$lang "${FLUTTER:-flutter}" test --dart-define=MUKI_SPONSORS=false \
    test/ui/store_shots_test.dart
done
# Play takes JPEG or PNG without an alpha channel; the test writes PNG with one.
for f in "$out"/*.png; do
  sips -s format jpeg -s formatOptions 92 "$f" --out "${f%.png}.jpg" >/dev/null
  rm "$f"
done
ls -l "$out"
