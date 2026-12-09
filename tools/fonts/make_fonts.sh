#!/usr/bin/env bash
# Rebuilds assets/fonts from the official google/fonts repository.
#
#   tools/fonts/make_fonts.sh [venv-dir]
#
# Needs: git, gh or curl, python3 with venv. It installs fonttools in a venv
# (default: a temp dir), downloads the files at the pinned commit, checks every
# download against the git blob sha that GitHub lists for it, then cuts the
# fonts down to the Latin glyphs the app needs.
#
# Fonts: Patrick Hand (titles) and Nunito (body and labels), SIL OFL 1.1. Owner
# decision 2026-12-09. Nunito is the variable font cut to wght 400 to 800.
set -euo pipefail

COMMIT=1179807583d55291a13604e30b6affd988d08bb4
REPO=google/fonts
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$HERE/../../assets/fonts
WORK=$(mktemp -d)
VENV=${1:-$WORK/venv}

# path-in-repo  expected-blob-sha  local-name
FILES=(
  "ofl/patrickhand/PatrickHand-Regular.ttf fb45ccdbd344ab7f9f4ae98792521405e48cda3e PatrickHand-src.ttf"
  "ofl/patrickhand/OFL.txt 4d5f9447f48357b6a4ac294604954b274059d119 OFL-PatrickHand.txt"
  "ofl/nunito/Nunito[wght].ttf 2ec1f4b0676c83ef33049db87b311171699e9192 Nunito-src.ttf"
  "ofl/nunito/OFL.txt c8210f08ca3cece05b4f7baa428afe8e1abe3293 OFL-Nunito.txt"
)

for entry in "${FILES[@]}"; do
  read -r path sha name <<<"$entry"
  curl -fsSL "https://raw.githubusercontent.com/$REPO/$COMMIT/$(printf %s "$path" | sed 's/\[/%5B/; s/\]/%5D/')" -o "$WORK/$name"
  got=$(git hash-object "$WORK/$name")
  [ "$got" = "$sha" ] || { echo "sha mismatch for $path: $got != $sha" >&2; exit 1; }
  echo "ok $sha $path"
done

[ -x "$VENV/bin/pyftsubset" ] || { python3 -m venv "$VENV"; "$VENV/bin/pip" install -q fonttools brotli; }

# Basic Latin, Latin-1 (nb, sv, fi), Latin Extended-A (loan names), common
# punctuation, the euro sign and the minus sign.
U='U+0020-007E,U+00A0-00FF,U+0100-017F,U+2013,U+2014,U+2018,U+2019,U+201A,U+201C,U+201D,U+201E,U+2022,U+2026,U+20AC,U+2212'
SUBSET=("$VENV/bin/pyftsubset" "--unicodes=$U" --no-hinting
  --layout-features=kern,liga,ccmp,locl,mark,mkmk)

mkdir -p "$OUT"
"${SUBSET[@]}" "$WORK/PatrickHand-src.ttf" --output-file="$OUT/PatrickHand-Regular.ttf"
"$VENV/bin/fonttools" varLib.instancer "$WORK/Nunito-src.ttf" wght=400:800 -o "$WORK/Nunito-lim.ttf" -q
"${SUBSET[@]}" "$WORK/Nunito-lim.ttf" --output-file="$OUT/Nunito-Variable.ttf"
cp "$WORK/OFL-PatrickHand.txt" "$WORK/OFL-Nunito.txt" "$OUT/"
ls -l "$OUT"
