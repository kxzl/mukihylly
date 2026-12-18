#!/usr/bin/env bash
# push.sh: put the recognition model and the catalog vectors into the debug app on the running emulator.
#
#   tools/recognition/push.sh [OUT_DIR]     OUT_DIR holds model.tflite and catalog.vec (default: tools/recognition/out)
#
# Same place as the image pack: <documents>/recognition/ inside the app's private folder (debug builds only, run-as).
# Takes the emu.sh lock around the device work. Nothing here is committed to the app; the files stay local.
# Environment: ADB, MUKI_SERIAL (default emulator-5554), MUKI_APP_ID, MUKI_LOCK.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:-$HERE/out}"
ADB="${ADB:-/opt/homebrew/share/android-commandlinetools/platform-tools/adb}"
SER="${MUKI_SERIAL:-emulator-5554}"
APP="${MUKI_APP_ID:-dev.example.mukihylly}"
DOCS="/data/data/$APP/app_flutter"
LOCK="${MUKI_LOCK:-${XDG_CACHE_HOME:-$HOME/.cache}/muki-emu/emu.lock}"

[[ -f "$OUT/model.tflite" && -f "$OUT/catalog.vec" ]] || { echo "need $OUT/model.tflite and $OUT/catalog.vec (see README)"; exit 1; }

for _ in $(seq 1 120); do
  if mkdir "$LOCK" 2>/dev/null; then echo $$ > "$LOCK/pid"; break; fi
  pid=$(cat "$LOCK/pid" 2>/dev/null || true)
  if [[ -n "$pid" ]] && ! kill -0 "$pid" 2>/dev/null; then rm -rf "$LOCK"; continue; fi
  sleep 1
done
[[ -d "$LOCK" && "$(cat "$LOCK/pid")" == "$$" ]] || { echo "could not take the emulator lock"; exit 1; }
trap 'rm -rf "$LOCK"' EXIT

"$ADB" -s "$SER" shell am force-stop "$APP"
for f in model.tflite catalog.vec; do "$ADB" -s "$SER" push "$OUT/$f" "/data/local/tmp/mk_$f" >/dev/null; done
"$ADB" -s "$SER" shell "run-as $APP sh -c 'umask 077; mkdir -p $DOCS/recognition; \
  cp /data/local/tmp/mk_model.tflite $DOCS/recognition/model.tflite; cp /data/local/tmp/mk_catalog.vec $DOCS/recognition/catalog.vec'"
"$ADB" -s "$SER" shell rm -f /data/local/tmp/mk_model.tflite /data/local/tmp/mk_catalog.vec
"$ADB" -s "$SER" shell run-as "$APP" ls -la "$DOCS/recognition"
echo "pushed. Start the app and look for the log line:"
echo "  $ADB -s $SER logcat -d | grep 'recognition:'"
