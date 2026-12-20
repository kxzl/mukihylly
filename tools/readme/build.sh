#!/usr/bin/env bash
# Builds the pictures in docs/readme/ from shots and frames of the sample catalog.
# See tools/readme/README.md. Needs Pillow (python3), ffmpeg, gifsicle, pngquant, oxipng.
#
#   tools/readme/build.sh SHOTS_DIR FRAMES_DIR
#
# SHOTS_DIR: the preview-shots folders (rd-shelf, rd-missing, ... see README.md).
# FRAMES_DIR: the output of test/ui/readme_frames_test.dart (tabs, heart, size).
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
shots=${1:?SHOTS_DIR}
frames=${2:?FRAMES_DIR}
out=$root/docs/readme
py=${PYTHON:-python3}
phone="$py $root/tools/readme/phone.py"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$out"

sips -s format png -Z 192 "$root/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-1024.png" --out "$out/icon.png" >/dev/null
$phone row "$out/hero.png" "$shots/rd-shelf/shelf-light.png" "$shots/rd-missing/missing-light.png" \
  "$shots/rd-overview/overview-light.png" "$shots/rd-dark/shelf-dark.png"
$phone row "$out/languages.png" "$shots/rd-lang-nb/missing-light-nb.png" \
  "$shots/rd-lang-sv/missing-light-sv.png" "$shots/rd-lang-fi/missing-light-fi.png"
$phone still "$shots/rd-shelf/shelf-light.png" "$out/shelf.png" 300
$phone still "$shots/rd-mug/mug-vd-1991-lantern-light.png" "$out/mug.png" 300
$phone still "$shots/rd-overview/overview-light.png" "$out/overview.png" 300
$phone still "$shots/rd-settings/settings-light.png" "$out/settings.png" 300

for m in tabs heart size; do
  $phone frames "$frames/$m" "$tmp/$m" 270
  ffmpeg -y -loglevel error -framerate 20 -i "$tmp/$m/%04d.png" \
    -vf "split[a][b];[a]palettegen=max_colors=128:reserve_transparent=1:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:alpha_threshold=128:diff_mode=rectangle" \
    -loop 0 "$tmp/$m.gif"
  gifsicle -O3 --lossy=40 "$tmp/$m.gif" -o "$out/$m.gif"
done

for f in "$out"/*.png; do
  pngquant --force --skip-if-larger --quality=70-95 --output "$f" "$f" || true
  oxipng -q --strip safe "$f"
done
ls -l "$out"
