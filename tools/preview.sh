#!/usr/bin/env bash
# Screenshot loop for design work: builds the web preview (lib/main_preview.dart),
# serves it on PORT and shoots routes x themes with headless Chrome at phone size.
# See docs/preview.md.
#
#   tools/preview.sh PORT [--no-build] [--keep] [route ...]
#
# No route given: every route of lib/ui/routes.dart. Output: preview-shots/.
# Environment: THEMES="light dark", LANGS="en", OWNED=some (none|some|all),
# EXTRA="scene=x&unlocked=1" (more query parameters), WIDTH=411, HEIGHT=914,
# SCALE=2, OUT=preview-shots, CHROME=<path to Chrome>.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

port=${1:?usage: tools/preview.sh PORT [--no-build] [--keep] [route ...]}
shift
build=1
keep=0
routes=()
for arg in "$@"; do
  case $arg in
    --no-build) build=0 ;;
    --keep) keep=1 ;;
    *) routes+=("$arg") ;;
  esac
done
if [ ${#routes[@]} -eq 0 ]; then
  routes=(
    /
    /shelf
    '/shelf?series=Valley Days'
    /missing
    '/missing?wishlist=1'
    /overview
    /mug/vd-1991-lantern
    /mug/sb-2003-tidepool
    /settings
    /settings/scenery
    /settings/thanks
    /settings/about
    /does-not-exist
  )
fi

themes=${THEMES:-"light dark"}
langs=${LANGS:-en}
owned=${OWNED:-some}
extra=${EXTRA:-}
width=${WIDTH:-411}
height=${HEIGHT:-914}
scale=${SCALE:-2}
out=${OUT:-preview-shots}
chrome=${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}
flutter=${FLUTTER:-flutter}

if [ "$build" = 1 ]; then
  "$flutter" build web --no-pub -t lib/main_preview.dart
fi
[ -f build/web/index.html ] || { echo "no build/web: run without --no-build" >&2; exit 1; }

# Chrome's smallest window is wider than a phone: the app runs in a phone-sized
# iframe, and the page passes its query and hash on.
cat > build/web/phone.html <<HTML
<!doctype html><body style="margin:0;background:#888">
<iframe id=f style="border:0;width:${width}px;height:${height}px"></iframe>
<script>f.src='/index.html'+location.search+location.hash</script>
HTML

serve_pid=
cleanup() {
  [ "$keep" = 1 ] && return
  [ -n "$serve_pid" ] && kill "$serve_pid" 2>/dev/null || true
}
trap cleanup EXIT
python3 -m http.server "$port" --bind 127.0.0.1 --directory build/web >build/preview-server.log 2>&1 &
serve_pid=$!
for _ in $(seq 20); do
  curl -sf -o /dev/null "http://127.0.0.1:$port/phone.html" && break
  sleep 0.25
done
curl -sf -o /dev/null "http://127.0.0.1:$port/phone.html" || { echo "server did not start on $port" >&2; exit 1; }

mkdir -p "$out" build/preview-chrome
for lang in $langs; do
  for theme in $themes; do
    for route in "${routes[@]}"; do
      name=$(printf '%s' "$route" | sed 's|^/||; s|[^A-Za-z0-9]\{1,\}|-|g; s|-$||')
      [ -n "$name" ] || name=home
      file="$out/$name-$theme"
      [ "$lang" = en ] || file="$file-$lang"
      query="theme=$theme&lang=$lang&owned=$owned${extra:+&$extra}"
      url="http://127.0.0.1:$port/phone.html?${query// /%20}#${route// /%20}"
      "$chrome" --headless=new --user-data-dir="$root/build/preview-chrome" \
        --no-first-run --hide-scrollbars --window-size="$width,$height" \
        --force-device-scale-factor="$scale" --virtual-time-budget=20000 \
        --screenshot="$root/$file.png" "$url" >/dev/null 2>&1 \
        || echo "shot failed: $url" >&2
      echo "$file.png"
    done
  done
done
if [ "$keep" = 1 ]; then
  echo "serving http://127.0.0.1:$port/phone.html#/shelf (stop it: kill $serve_pid)"
fi
