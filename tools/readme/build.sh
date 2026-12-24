#!/usr/bin/env bash
# Makes every picture of the README again, in docs/readme/, from the app in this checkout.
#
#   tools/readme/build.sh
#
# Takes a few minutes. Needs macOS (sips), uv (brings Pillow), pngquant and oxipng:
# brew install uv pngquant oxipng. FLUTTER names another flutter; RAW=<folder> keeps the raw
# pictures there. What is made and the rules: tools/readme/README.md.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
out=$root/docs/readme
cd "$root"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
raw=${RAW:-$tmp/raw}
if [ -e "$raw" ] && [ -n "$(ls -A "$raw")" ]; then
  echo "RAW must be a new or empty folder: $raw" >&2
  exit 1
fi
mkdir -p "$raw"
raw=$(cd "$raw" && pwd)

# The Google Play version of the app: no sponsor page.
README_FRAMES="$raw" "${FLUTTER:-flutter}" test --dart-define=MUKI_SPONSORS=false \
  test/ui/readme_frames_test.dart

new=$tmp/new
mkdir -p "$new"
uv run --quiet tools/readme/pictures.py "$raw" "$new"
sips -s format png -Z 192 ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-1024.png \
  --out "$new/icon.png" >/dev/null
pngquant --force --skip-if-larger --quality=70-95 --output "$new/icon.png" "$new/icon.png" || true
oxipng -q --strip safe "$new/icon.png"

# Only when all of it worked: the old pictures go, so none stays that nothing makes.
rm -f "$out"/*.png "$out"/*.gif "$out"/*.webp
cp "$new"/* "$out/"

# Every picture the README names is there, and every picture here is named.
status=0
for f in "$out"/*.png "$out"/*.webp; do
  grep -q "docs/readme/$(basename "$f")" README.md || { echo "not in the README: $f" >&2; status=1; }
done
for f in $(grep -oE 'docs/readme/[A-Za-z0-9._-]+\.(png|webp|gif|svg)' README.md | sort -u); do
  [ -f "$f" ] || { echo "the README names a missing picture: $f" >&2; status=1; }
done
ls -l "$out"
du -ch "$out"/*.png "$out"/*.webp | tail -1
exit $status
