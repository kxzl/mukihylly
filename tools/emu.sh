#!/usr/bin/env bash
# emu.sh: drive the headless Android emulator (AVD "muki") to test the Mukihylly app through adb.
#
# Usage: tools/emu.sh <command> [args]
#
#   check                       Report SDK tools, hardware acceleration and the AVD. Safe to run any time.
#   start                       Boot AVD "muki" headless and wait up to 180 s for boot. Does nothing if it is
#                               already booted, and waits instead of starting a second one if it is booting.
#   stop                        Shut the emulator down and wait until the process is gone.
#   status                      Show whether the emulator is up and booted. Safe to run any time.
#   install                     flutter build apk --debug, then adb install -r.
#   launch                      Start the app on the emulator.
#   seed <json>                 Write a collection file (marks, values, notes, settings) into the installed
#                               debug app. Stops the app first; run launch afterwards. See tools/emu/.
#   reset-data                  Clear all app data (pm clear): back to a first run.
#   shot <name>                 Screenshot to $MUKI_SHOTS/<name>.png and print the path.
#   tap X Y                     Tap at pixel coordinates.
#   swipe X1 Y1 X2 Y2 [ms]      Swipe (default 300 ms).
#   text "<string>"             Type into the focused field (ASCII only).
#   key <KEYCODE>               Send a key event, e.g. KEYCODE_ENTER or 66.
#   back                        Press Back.
#   ui                          List on-screen nodes with text, content-desc and centre point.
#   logs                        Last 200 Flutter log lines.
#   set-motion reduced|normal   Turn system animations off (0) or on (1).
#   dark on|off                 Force night mode on or off.
#
# Environment (all optional):
#   ANDROID_HOME   SDK root (default: $ANDROID_SDK_ROOT, else the Homebrew SDK on macOS, else
#                  ~/Library/Android/sdk on macOS or $HOME/opt/android-sdk on Linux)
#   FLUTTER        flutter binary (default $HOME/opt/flutter/bin/flutter, then PATH)
#   JAVA_HOME      JDK for the APK build (macOS: Homebrew openjdk@17 is used if JAVA_HOME is unset)
#   MUKI_APP_ID    application id (default: applicationId in android/app/build.gradle.kts)
#   MUKI_STATE     state folder (default ${XDG_CACHE_HOME:-$HOME/.cache}/muki-emu): lock, boot log, screenshots
#   MUKI_SHOTS     screenshot folder (default $MUKI_STATE/shots)
#   MUKI_LOCK      lock path (default $MUKI_STATE/emu.lock). All agents on one machine must use the same one.
#   MUKI_SERIAL    adb serial (default emulator-5554); start also uses its number as the emulator port
#   MUKI_GPU       emulator -gpu mode (default host; the software modes crash, see docs/emulator.md)
#
# One driver at a time: every command that touches the device takes $MUKI_LOCK (a directory made with
# mkdir, so it works on Linux and macOS) and waits up to 120 s for it, then fails with "busy". A lock
# whose owner process is gone is taken over. Boot log: $MUKI_STATE/emu.log.
# Linux: start needs /dev/kvm (AMD SVM enabled in BIOS). macOS: the emulator uses HVF. See docs/emulator.md.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

OS="$(uname -s)"

default_sdk() {
  local d
  for d in /opt/homebrew/share/android-commandlinetools "$HOME/Library/Android/sdk" "$HOME/opt/android-sdk"; do
    if [[ -d "$d/platform-tools" || -d "$d/emulator" ]]; then printf '%s\n' "$d"; return; fi
  done
  printf '%s\n' "$HOME/opt/android-sdk"
}

export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$(default_sdk)}}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"

if [[ -z "${FLUTTER:-}" ]]; then
  if [[ -x "$HOME/opt/flutter/bin/flutter" ]]; then
    FLUTTER="$HOME/opt/flutter/bin/flutter"
  else
    FLUTTER="$(command -v flutter || true)"
  fi
fi

if [[ -z "${JAVA_HOME:-}" && "$OS" == Darwin ]]; then
  for d in /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home "$(/usr/libexec/java_home -v 17 2>/dev/null || true)"; do
    if [[ -n "$d" && -x "$d/bin/java" ]]; then export JAVA_HOME="$d"; break; fi
  done
fi

AVD_NAME=muki
AVD_HOME="${ANDROID_AVD_HOME:-$HOME/.android/avd}"
SERIAL="${MUKI_SERIAL:-emulator-5554}"
STATE="${MUKI_STATE:-${XDG_CACHE_HOME:-$HOME/.cache}/muki-emu}"
SHOTS="${MUKI_SHOTS:-$STATE/shots}"
EMU_LOG="$STATE/emu.log"
LOCK="${MUKI_LOCK:-$STATE/emu.lock}"
KVM_MSG="No /dev/kvm: enable SVM Mode in BIOS (AMD) and reboot"

die() { printf 'emu.sh: %s\n' "$*" >&2; exit 1; }
info() { printf '%s\n' "$*"; }

kvm_state() {
  if [[ "$OS" == Darwin ]]; then
    echo hvf
  elif [[ ! -e /dev/kvm ]]; then
    echo missing
  elif [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
    echo noaccess
  else
    echo ok
  fi
}

require_kvm() {
  case "$(kvm_state)" in
    ok|hvf) ;;
    missing) die "$KVM_MSG" ;;
    noaccess) die "/dev/kvm exists but $USER cannot read and write it. Add the user to the kvm group (sudo usermod -aG kvm $USER), then log out and back in." ;;
  esac
}

avd_exists() { [[ -f "$AVD_HOME/$AVD_NAME.ini" ]]; }

app_id() {
  if [[ -n "${MUKI_APP_ID:-}" ]]; then
    printf '%s\n' "$MUKI_APP_ID"
    return
  fi
  local f="$ROOT/android/app/build.gradle.kts" id=""
  if [[ -f "$f" ]]; then
    id="$(sed -n 's/^[[:space:]]*applicationId[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$f" | head -n 1)"
  fi
  [[ -n "$id" ]] || die "no applicationId in $f. Set MUKI_APP_ID."
  printf '%s\n' "$id"
}

LOCK_HELD=0

release_lock() {
  if (( LOCK_HELD )); then rm -rf "$LOCK"; LOCK_HELD=0; fi
}

# Take the device lock once per run, for up to 120 s. The lock is a directory (mkdir is atomic on Linux and
# macOS) with the owner's pid inside. A lock whose owner is gone is taken over. It is released on exit.
# Being a directory and not a file descriptor, it is never inherited by the emulator or adb daemons.
lock_device() {
  (( LOCK_HELD )) && return 0
  mkdir -p "$(dirname "$LOCK")"
  local deadline=$((SECONDS + 120)) pid
  while ! mkdir "$LOCK" 2>/dev/null; do
    pid="$(cat "$LOCK/pid" 2>/dev/null || true)"
    if [[ -n "$pid" ]]; then
      if ! kill -0 "$pid" 2>/dev/null; then rm -rf "$LOCK"; continue; fi
    elif [[ -d "$LOCK" ]] && [[ -z "$(find "$LOCK" -maxdepth 0 -mmin -1 2>/dev/null)" ]]; then
      rm -rf "$LOCK"; continue  # no owner recorded for over a minute: stale
    fi
    (( SECONDS < deadline )) || die "busy: another agent is driving the emulator (waited 120 s). Retry later. Lock: $LOCK"
    sleep 1
  done
  LOCK_HELD=1
  trap release_lock EXIT
  printf '%s\n' "$$" > "$LOCK/pid"
}

ensure_adb() {
  command -v adb >/dev/null || die "adb not found in $ANDROID_HOME/platform-tools"
  adb start-server >/dev/null 2>&1 || true
}

device_state() { adb -s "$SERIAL" get-state 2>/dev/null || true; }

boot_done() { adb -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true; }

need_device() {
  ensure_adb
  [[ "$(device_state)" == device ]] || die "no ready device $SERIAL. Run tools/emu.sh start first (status shows the state)."
}

cmd_check() {
  local rc=0 t
  info "ANDROID_HOME: $ANDROID_HOME"
  for t in emulator/emulator platform-tools/adb cmdline-tools/latest/bin/sdkmanager cmdline-tools/latest/bin/avdmanager; do
    if [[ -x "$ANDROID_HOME/$t" ]]; then info "ok       $t"; else info "MISSING  $ANDROID_HOME/$t"; rc=1; fi
  done
  if [[ -n "$FLUTTER" && -x "$FLUTTER" ]]; then info "ok       flutter: $FLUTTER"; else info "MISSING  flutter (set FLUTTER=...)"; rc=1; fi
  if command -v python3 >/dev/null; then info "ok       python3 (for ui)"; else info "MISSING  python3 (needed by ui)"; rc=1; fi
  case "$(kvm_state)" in
    ok) info "ok       /dev/kvm read and write" ;;
    hvf) info "ok       macOS Hypervisor.framework (no /dev/kvm needed)" ;;
    missing) info "$KVM_MSG"; rc=1 ;;
    noaccess) info "/dev/kvm exists but $USER has no read and write access (kvm group)"; rc=1 ;;
  esac
  if [[ "$OS" == Darwin ]]; then
    if [[ -n "${JAVA_HOME:-}" ]]; then info "ok       JAVA_HOME: $JAVA_HOME"; else info "MISSING  JAVA_HOME (brew install openjdk@17)"; rc=1; fi
  fi
  if avd_exists; then
    info "ok       AVD $AVD_NAME: $AVD_HOME/$AVD_NAME.avd"
  else
    info "MISSING  AVD $AVD_NAME in $AVD_HOME (see docs/emulator.md)"; rc=1
  fi
  info "app id:   $(app_id 2>/dev/null || echo unknown)"
  if (( rc == 0 )); then info "READY"; else info "NOT READY (see above)"; fi
  return "$rc"
}

cmd_status() {
  ensure_adb
  info "accel:    $(kvm_state)"
  local st
  st="$(device_state)"
  if [[ -z "$st" ]]; then
    info "emulator: not running ($SERIAL)"
    return 0
  fi
  info "emulator: $SERIAL state=$st"
  if [[ "$st" == device ]]; then
    info "boot_completed: $(boot_done)"
  fi
}

# Is an emulator process for our AVD alive? (It may be booting, or adb may not see it yet.)
emu_running() { pgrep -f -- "[q]emu-system[^ ]* -avd $AVD_NAME( |\$)" >/dev/null; }

cmd_start() {
  [[ -x "$ANDROID_HOME/emulator/emulator" ]] || die "emulator binary missing: sdkmanager emulator"
  avd_exists || die "AVD $AVD_NAME missing in $AVD_HOME"
  require_kvm
  ensure_adb
  local pid="" deadline=$((SECONDS + 180))
  if [[ "$(device_state)" == device && "$(boot_done)" == 1 ]]; then
    info "already booted: $SERIAL"
    return 0
  else
    if emu_running; then
      info "emulator $AVD_NAME is already starting, waiting for boot"
    else
      [[ -z "$(device_state)" ]] || die "$SERIAL is attached but is not AVD $AVD_NAME (state $(device_state)). Run tools/emu.sh stop."
      info "starting AVD $AVD_NAME headless, log: $EMU_LOG"
      # -port pins the serial. A new session (setsid) and nohup keep the emulator alive after we exit.
      mkdir -p "$STATE"
      : > "$EMU_LOG"
      local detach
      if command -v setsid >/dev/null; then
        detach=(setsid nohup)
      else
        detach=(python3 -c 'import os,sys; os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' nohup)
      fi
      "${detach[@]}" "$ANDROID_HOME/emulator/emulator" -avd "$AVD_NAME" -port "${SERIAL#emulator-}" \
        -no-window -no-audio -no-boot-anim -no-snapshot-save -gpu "${MUKI_GPU:-host}" \
        >>"$EMU_LOG" 2>&1 </dev/null &
      pid=$!
    fi
    info "waiting for boot (up to 180 s)"
    while (( SECONDS < deadline )); do
      if [[ "$(device_state)" == device && "$(boot_done)" == 1 ]]; then break; fi
      if [[ -n "$pid" ]] && ! kill -0 "$pid" 2>/dev/null; then die "emulator exited early. See $EMU_LOG"; fi
      sleep 2
    done
    [[ "$(device_state)" == device && "$(boot_done)" == 1 ]] || die "not booted after 180 s. See $EMU_LOG"
  fi
  adb -s "$SERIAL" shell svc power stayon true >/dev/null
  adb -s "$SERIAL" shell settings put system screen_off_timeout 2147483647 >/dev/null
  info "booted: $SERIAL. Screen stays on, screen timeout off. Animations stay on."
}

cmd_stop() {
  ensure_adb
  if [[ -z "$(device_state)" ]] && ! emu_running; then
    info "not running"
    return 0
  fi
  adb -s "$SERIAL" emu kill >/dev/null 2>&1 || true
  local deadline=$((SECONDS + 60))
  while { [[ -n "$(device_state)" ]] || emu_running; } && (( SECONDS < deadline )); do sleep 1; done
  if emu_running; then
    pkill -f -- "[q]emu-system[^ ]* -avd $AVD_NAME( |\$)" || true
    sleep 2
  fi
  if [[ -n "$(device_state)" ]] || emu_running; then die "emulator still running after 60 s"; fi
  info "stopped"
}

cmd_install() {
  [[ -n "$FLUTTER" && -x "$FLUTTER" ]] || die "flutter not found. Set FLUTTER=/path/to/flutter/bin/flutter"
  local apk="$ROOT/build/app/outputs/flutter-apk/app-debug.apk"
  need_device  # fail fast, before a long build
  # Build unlocked: it does not touch the device and can take minutes.
  local build=(build apk --debug)
  # An Apple-silicon or arm64 host runs an arm64 AVD: build only that ABI (much faster).
  case "$(uname -m)" in arm64|aarch64) build+=(--target-platform android-arm64) ;; esac
  (cd "$ROOT" && "$FLUTTER" "${build[@]}")
  [[ -s "$apk" ]] || die "APK not found: $apk"
  lock_device
  need_device
  local out
  out="$(adb -s "$SERIAL" install -r -d "$apk" 2>&1)" || die "install failed: $out"
  grep -q Success <<<"$out" || die "install failed: $out"
  info "installed $(app_id) from $apk"
}

cmd_launch() {
  need_device
  local id comp out
  id="$(app_id)"
  # Resolve the launcher activity (monkey and "am start -p" do not start it reliably on every image).
  comp="$(adb -s "$SERIAL" shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$id" 2>/dev/null | tr -d '\r' | tail -n 1)"
  [[ "$comp" == "$id"/* ]] || die "$id has no launcher activity (is it installed? run tools/emu.sh install)"
  out="$(adb -s "$SERIAL" shell am start -n "$comp" 2>&1)" || true
  ! grep -q "Error" <<<"$out" || die "could not launch $id: $out"
  info "launched $comp"
}

# adb run-as works on debug builds only. DOCS is the app documents folder (path_provider on Android).
DOCS=app_flutter

SEED_PY='
import json, sys
try:
    doc = json.load(open(sys.argv[1], encoding="utf-8"))
except (OSError, ValueError) as e:
    sys.exit("cannot read seed file: %s" % e)
if not isinstance(doc, dict):
    sys.exit("seed file must be a JSON object with \"entries\" and optional \"settings\"")
doc.setdefault("schema", 1)
if doc["schema"] != 1:
    sys.exit("seed schema must be 1")
entries = doc.setdefault("entries", {})
if not isinstance(entries, dict):
    sys.exit("\"entries\" must be an object of mug id -> entry")
for k, v in entries.items():
    if not isinstance(v, dict) or v.get("mark") not in ("owned", "wishlist"):
        sys.exit("entry %s needs \"mark\": \"owned\" or \"wishlist\"" % k)
doc.setdefault("settings", {})
sys.stdout.write(json.dumps(doc, ensure_ascii=False))
'

cmd_seed() {
  [[ $# -eq 1 && -f "$1" ]] || die "usage: emu.sh seed <json file>  (example: tools/emu/seed-example.json)"
  command -v python3 >/dev/null || die "python3 is needed by seed"
  local json id
  json="$(python3 -I -c "$SEED_PY" "$1")" || die "bad seed file $1"
  need_device
  id="$(app_id)"
  adb -s "$SERIAL" shell pm path "$id" 2>/dev/null | grep -q package: || die "$id is not installed. Run tools/emu.sh install first."
  # Stop the app so it cannot write its old state over the seed when it goes to the background.
  adb -s "$SERIAL" shell am force-stop "$id"
  printf '%s' "$json" | adb -s "$SERIAL" shell "run-as $id sh -c 'umask 077; mkdir -p $DOCS && cat > $DOCS/user_data.json.part && mv $DOCS/user_data.json.part $DOCS/user_data.json && rm -f $DOCS/user_data.json.bad'" \
    || die "run-as failed: is $id a debug build?"
  info "seeded $id from $1 ($(python3 -I -c 'import json,sys; print(len(json.loads(sys.argv[1])["entries"]))' "$json") entries). Run tools/emu.sh launch."
}

cmd_reset_data() {
  need_device
  local id out
  id="$(app_id)"
  out="$(adb -s "$SERIAL" shell pm clear "$id" 2>&1)" || true
  grep -q Success <<<"$out" || die "pm clear failed: $out"
  info "cleared all data of $id"
}

cmd_shot() {
  local name="${1:-}"
  [[ "$name" =~ ^[A-Za-z0-9._-]+$ ]] || die "usage: emu.sh shot <name>  (letters, digits, . _ -)"
  need_device
  mkdir -p "$SHOTS"
  local out="$SHOTS/$name.png"
  adb -s "$SERIAL" exec-out screencap -p > "$out.tmp" || { rm -f "$out.tmp"; die "screencap failed"; }
  [[ -s "$out.tmp" ]] || { rm -f "$out.tmp"; die "screenshot is empty"; }
  mv "$out.tmp" "$out"
  info "$out"
}

cmd_tap() {
  [[ $# -eq 2 && "$1" =~ ^[0-9]+$ && "$2" =~ ^[0-9]+$ ]] || die "usage: emu.sh tap X Y"
  need_device
  adb -s "$SERIAL" shell input tap "$1" "$2"
}

cmd_swipe() {
  [[ $# -ge 4 && $# -le 5 ]] || die "usage: emu.sh swipe X1 Y1 X2 Y2 [ms]"
  local ms="${5:-300}" n
  for n in "$1" "$2" "$3" "$4" "$ms"; do
    [[ "$n" =~ ^[0-9]+$ ]] || die "swipe takes whole numbers only, got: $n"
  done
  need_device
  adb -s "$SERIAL" shell input swipe "$1" "$2" "$3" "$4" "$ms"
}

# input text: %s stands for a space; other non-alphanumerics are backslash-escaped for the device shell.
encode_text() {
  printf '%s' "$1" | sed -e 's/[^A-Za-z0-9]/\\&/g' -e 's/\\ /%s/g'
}

cmd_text() {
  [[ $# -ge 1 ]] || die 'usage: emu.sh text "<string>"'
  local enc
  enc="$(encode_text "$1")"
  need_device
  adb -s "$SERIAL" shell input text "$enc"
}

cmd_key() {
  local k="${1:-}"
  [[ -n "$k" ]] || die "usage: emu.sh key <KEYCODE>"
  k="$(printf '%s' "$k" | tr '[:lower:]' '[:upper:]')"
  if [[ ! "$k" =~ ^[0-9]+$ && "$k" != KEYCODE_* ]]; then k="KEYCODE_$k"; fi
  [[ "$k" =~ ^(KEYCODE_[A-Z0-9_]+|[0-9]+)$ ]] || die "bad keycode: $k"
  need_device
  adb -s "$SERIAL" shell input keyevent "$k"
}

cmd_back() {
  need_device
  adb -s "$SERIAL" shell input keyevent KEYCODE_BACK
}

UI_PY='
import sys, re
import xml.etree.ElementTree as ET
root = ET.fromstring(sys.stdin.buffer.read())
for n in root.iter("node"):
    text = n.get("text", "")
    desc = n.get("content-desc", "")
    if not text and not desc:
        continue
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds", ""))
    if not m:
        continue
    x1, y1, x2, y2 = map(int, m.groups())
    if x2 <= x1 or y2 <= y1:
        continue
    cx, cy = (x1 + x2) // 2, (y1 + y2) // 2
    star = "*" if n.get("clickable") == "true" else " "
    print(f"{star} tap {cx} {cy}  [{x1},{y1}][{x2},{y2}]  text=\"{text}\"  desc=\"{desc}\"")
'

cmd_ui() {
  need_device
  local tries=0
  until adb -s "$SERIAL" shell uiautomator dump /sdcard/muki-ui.xml >/dev/null 2>&1; do
    tries=$((tries + 1))
    (( tries < 3 )) || die "uiautomator dump failed (screen busy?)"
    sleep 1
  done
  adb -s "$SERIAL" exec-out cat /sdcard/muki-ui.xml | python3 -c "$UI_PY"
}

cmd_logs() {
  need_device
  adb -s "$SERIAL" logcat -d -t 200 'flutter:V' '*:S'
}

cmd_set_motion() {
  local scale
  case "${1:-}" in
    reduced) scale=0 ;;
    normal) scale=1 ;;
    *) die "usage: emu.sh set-motion reduced|normal" ;;
  esac
  need_device
  local s
  for s in animator_duration_scale transition_animation_scale window_animation_scale; do
    adb -s "$SERIAL" shell settings put global "$s" "$scale"
  done
  info "motion: $1 (animation scales set to $scale)"
}

cmd_dark() {
  local mode
  case "${1:-}" in
    on) mode=yes ;;
    off) mode=no ;;
    *) die "usage: emu.sh dark on|off" ;;
  esac
  need_device
  adb -s "$SERIAL" shell cmd uimode night "$mode"
  info "dark mode: $1"
}

usage() { sed -n '3,/^$/p' "$0" | sed 's/^# \{0,1\}//' | sed '$d'; }

main() {
  local cmd="${1:-help}"
  shift || true
  case "$cmd" in
    check) cmd_check ;;
    status) cmd_status ;;
    start) lock_device; cmd_start ;;
    stop) lock_device; cmd_stop ;;
    install) cmd_install ;;
    launch) lock_device; cmd_launch ;;
    seed) lock_device; cmd_seed "$@" ;;
    reset-data) lock_device; cmd_reset_data ;;
    shot) lock_device; cmd_shot "$@" ;;
    tap) lock_device; cmd_tap "$@" ;;
    swipe) lock_device; cmd_swipe "$@" ;;
    text) lock_device; cmd_text "$@" ;;
    key) lock_device; cmd_key "$@" ;;
    back) lock_device; cmd_back ;;
    ui) lock_device; cmd_ui ;;
    logs) lock_device; cmd_logs ;;
    set-motion) lock_device; cmd_set_motion "$@" ;;
    dark) lock_device; cmd_dark "$@" ;;
    help|-h|--help) usage ;;
    *) usage >&2; die "unknown command: $cmd" ;;
  esac
}

main "$@"
