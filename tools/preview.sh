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
# Exit status: 1 if the port is taken, the server does not start, or any shot fails
# (a file name is printed only for a shot that worked).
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
    /settings/sponsors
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

# Fail before the build, and not after a server that failed to bind: a `curl` to a
# port that another server holds would succeed and shoot the wrong content.
case $port in *[!0-9]* | '') echo "port must be a number: $port" >&2; exit 1 ;; esac
if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "port $port is already in use (lsof -nP -iTCP:$port -sTCP:LISTEN): choose another" >&2
  exit 1
fi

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
profile=
cleanup() {
  [ -n "$profile" ] && rm -rf "$profile"
  [ "$keep" = 1 ] && return 0
  [ -n "$serve_pid" ] && kill "$serve_pid" 2>/dev/null || true
}
trap cleanup EXIT
python3 -m http.server "$port" --bind 127.0.0.1 --directory build/web >build/preview-server.log 2>&1 &
serve_pid=$!
# Ready means: our server is alive, answers, and is the one that listens on the port.
ready=0
for _ in $(seq 40); do
  if ! kill -0 "$serve_pid" 2>/dev/null; then
    echo "server died on port $port (see build/preview-server.log)" >&2
    exit 1
  fi
  if curl -sf -o /dev/null "http://127.0.0.1:$port/phone.html" &&
    kill -0 "$serve_pid" 2>/dev/null &&
    lsof -nP -iTCP:"$port" -sTCP:LISTEN -t 2>/dev/null | grep -qx "$serve_pid"; then
    ready=1
    break
  fi
  sleep 0.25
done
[ "$ready" = 1 ] || { echo "server did not start on $port" >&2; exit 1; }

# A profile of its own for each run: a Chrome from the last run that is still closing
# holds the shared one, and the next shot then fails.
mkdir -p "$out" build
profile=$(mktemp -d "$root/build/preview-chrome.XXXXXX")
failed=0
for lang in $langs; do
  for theme in $themes; do
    for route in "${routes[@]}"; do
      name=$(printf '%s' "$route" | sed 's|^/||; s|[^A-Za-z0-9]\{1,\}|-|g; s|-$||')
      [ -n "$name" ] || name=home
      file="$out/$name-$theme"
      [ "$lang" = en ] || file="$file-$lang"
      query="theme=$theme&lang=$lang&owned=$owned${extra:+&$extra}"
      url="http://127.0.0.1:$port/phone.html?${query// /%20}#${route// /%20}"
      shot=0
      # Two tries: headless Chrome sometimes fails on a loaded machine.
      for _ in 1 2; do
        rm -f "$root/$file.png"
        if "$chrome" --headless=new --user-data-dir="$profile" \
          --no-first-run --hide-scrollbars --window-size="$width,$height" \
          --force-device-scale-factor="$scale" --virtual-time-budget=20000 \
          --screenshot="$root/$file.png" "$url" >/dev/null 2>&1 &&
          [ -s "$root/$file.png" ]; then
          shot=1
          break
        fi
      done
      if [ "$shot" = 1 ]; then
        echo "$file.png"
      else
        echo "shot failed: $url" >&2
        failed=$((failed + 1))
      fi
    done
  done
done
if [ "$keep" = 1 ]; then
  echo "serving http://127.0.0.1:$port/phone.html#/shelf (stop it: kill $serve_pid)"
fi
if [ "$failed" -gt 0 ]; then
  echo "$failed shot(s) failed" >&2
  exit 1
fi
