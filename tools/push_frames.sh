#!/usr/bin/env bash
# push_frames.sh: put picture files into the debug app on the running emulator as the "camera" of
# `--dart-define=FRAMES=fake` (a debug build: the live scan streams them as frames, 3 s each with a blank gap).
#
#   tools/push_frames.sh DIR     DIR holds .png/.jpg/.webp files (for example the e2e-*.png test photos)
#
# Same place as the image pack: <documents>/fake-frames/ inside the app's private folder (debug builds only, run-as),
# because an app cannot read /sdcard/Pictures without a media permission. Takes the emu.sh lock around the device work.
# Environment: ADB, MUKI_SERIAL (default emulator-5554), MUKI_APP_ID, MUKI_LOCK.
set -euo pipefail
SRC="${1:?usage: push_frames.sh DIR}"
ADB="${ADB:-/opt/homebrew/share/android-commandlinetools/platform-tools/adb}"
SER="${MUKI_SERIAL:-emulator-5554}"
APP="${MUKI_APP_ID:-dev.example.mukihylly}"
DOCS="/data/data/$APP/app_flutter"
LOCK="${MUKI_LOCK:-${XDG_CACHE_HOME:-$HOME/.cache}/muki-emu/emu.lock}"

for _ in $(seq 1 120); do
  if mkdir "$LOCK" 2>/dev/null; then echo $$ > "$LOCK/pid"; break; fi
  pid=$(cat "$LOCK/pid" 2>/dev/null || true)
  if [[ -n "$pid" ]] && ! kill -0 "$pid" 2>/dev/null; then rm -rf "$LOCK"; continue; fi
  sleep 1
done
[[ -d "$LOCK" && "$(cat "$LOCK/pid")" == "$$" ]] || { echo "could not take the emulator lock"; exit 1; }
trap 'rm -rf "$LOCK"' EXIT

"$ADB" -s "$SER" shell "rm -rf /data/local/tmp/mk_frames; mkdir -p /data/local/tmp/mk_frames"
shopt -s nullglob nocaseglob
files=("$SRC"/*.png "$SRC"/*.jpg "$SRC"/*.jpeg "$SRC"/*.webp)
[[ ${#files[@]} -gt 0 ]] || { echo "no pictures in $SRC"; exit 1; }
for f in "${files[@]}"; do "$ADB" -s "$SER" push "$f" /data/local/tmp/mk_frames/ >/dev/null; done
"$ADB" -s "$SER" shell "run-as $APP sh -c 'umask 077; rm -rf $DOCS/fake-frames; mkdir -p $DOCS/fake-frames; cp /data/local/tmp/mk_frames/* $DOCS/fake-frames/'"
"$ADB" -s "$SER" shell rm -rf /data/local/tmp/mk_frames
"$ADB" -s "$SER" shell run-as "$APP" ls "$DOCS/fake-frames"
