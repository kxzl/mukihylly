# Android emulator for testing the app

`tools/emu.sh` boots a headless Android emulator and drives the Mukihylly app through adb. A human or an agent
can use it. It runs on the Linux desktop (x86_64 AVD, KVM) and on an Apple-silicon Mac (arm64 AVD, HVF).

## One-time setup

### Linux desktop

The SDK and the AVD are already set up on the desktop:

- Emulator 37.3.10 and system image `system-images;android-36;google_apis;x86_64`, in the Android SDK at
  `$HOME/opt/android-sdk`.
- AVD `muki`: Pixel 7 profile, 4096 MB RAM, 4 GB data partition.
- GPU: `-gpu host` (the real GPU, works headless). Override with `MUKI_GPU=<mode>`. Do not use `swiftshader_indirect`, `swiftshader`, `swangle_indirect` or `guest` on emulator 37.3.10: the host gfxstream renderer crashes (SIGSEGV at start, or SIGILL in the GLES decoder on the first Flutter frame).

The emulator needs hardware virtualisation. On the AMD desktop, enable **SVM Mode** in the BIOS and reboot.
Then check that `/dev/kvm` exists and that your user can use it:

    tools/emu.sh check

If `check` prints `No /dev/kvm: enable SVM Mode in BIOS (AMD) and reboot`, the BIOS step is still open.

### macOS (Apple silicon)

- SDK from Homebrew (`brew install --cask android-commandlinetools`): `/opt/homebrew/share/android-commandlinetools`.
  The script finds it, or `~/Library/Android/sdk`, or `$HOME/opt/android-sdk`; set `ANDROID_HOME` to override.
- AVD `muki` on the `android-36` `google_apis` `arm64-v8a` image. The emulator uses Hypervisor.framework, so there is
  no `/dev/kvm` step, and `check` reports `hvf`.
- JDK 17 for the APK build: Homebrew `openjdk@17`. The script sets `JAVA_HOME` to it if `JAVA_HOME` is empty.
- `install` builds only `android-arm64` on an arm64 host (about 80 s cold, faster than all ABIs).
- Boot from the snapshot takes about 10 s. Cold build of the APK takes 80 to 150 s.
- `flock` and `setsid` do not exist on macOS. The script does not need them (see "One driver at a time").

## Daily use

    tools/emu.sh check            # SDK, /dev/kvm, AVD and app id
    tools/emu.sh start            # boot headless, up to 180 s
    tools/emu.sh install          # flutter build apk --debug, then adb install -r
    tools/emu.sh launch           # start the app
    tools/emu.sh seed tools/emu/seed-example.json   # load test data (stops the app; run launch after)
    tools/emu.sh reset-data       # clear all app data (first-run state)
    tools/emu.sh ui               # list on-screen labels with their tap points
    tools/emu.sh tap 540 1200
    tools/emu.sh swipe 540 1600 540 600 300
    tools/emu.sh text "hello"
    tools/emu.sh key KEYCODE_ENTER
    tools/emu.sh back
    tools/emu.sh shot home        # writes ~/.cache/muki-emu/shots/home.png
    tools/emu.sh logs             # last 200 Flutter log lines
    tools/emu.sh stop

`start` is safe to repeat: it does nothing when the emulator is booted, and waits when it is still booting.
It pins the emulator to the port of `MUKI_SERIAL` (default `emulator-5554`). `stop` waits until the
emulator process is gone.

Other commands:

- `status`: is the emulator up and booted. It does not lock the device.
- `set-motion reduced|normal`: turns system animations off or on, to test the reduced-motion path.
- `dark on|off`: forces night mode.

Run `tools/emu.sh help` for the full list.

## One driver at a time

Only one agent or person may drive the emulator at once. Every command that touches the device takes a lock and
holds it until the command ends. The lock is a directory (made with `mkdir`, which is atomic on Linux and macOS)
with the owner's pid inside, at `$MUKI_LOCK` (default `~/.cache/muki-emu/emu.lock`). If another run holds it, your
command waits up to 120 s and then stops with `busy: another agent is driving the emulator`. Wait and retry.
A lock whose owner process has died is taken over at once. `check` and `status` never lock.

Every agent on the machine must use the same `MUKI_LOCK`, so do not change it for one session.

`install` builds the APK before it takes the lock, so a long build does not block others.

## Test data

The app keeps the collection (marks, values, copies, notes) and the settings in one file, `user_data.json`, in the
app documents folder (`/data/data/<app id>/app_flutter/` on Android). See `lib/data/collection_file.dart`.

- `seed <json>` checks the file, stops the app, and writes it as `user_data.json` through `adb shell run-as`.
  This works on debug builds only, so run `install` first. Run `launch` afterwards. A seed file is
  `{"entries": {"<mug id>": {"mark": "owned"|"wishlist", "added": "yyyy-mm-dd", "value": 25, "currency": "EUR",
  "duplicates": 1, "note": "..."}}, "settings": {...}}`. Only `mark` is required. `schema` is added if missing.
  Mug ids must exist in the catalog the app shows (the bundled `assets/catalog/sample.json` unless a newer
  catalog has been downloaded); other ids are kept but not shown. Photos are not seeded.
- `tools/emu/seed-example.json` is an example with five owned mugs (one with two copies), two wishlist mugs, notes and
  values, using the ids in the sample catalog.
- `reset-data` runs `pm clear`: all app data, the cached catalog and the settings are gone, and the next launch is a
  first run. It does not uninstall the app.

## Screenshots

`shot <name>` saves `$MUKI_SHOTS/<name>.png` (default `~/.cache/muki-emu/shots`) and prints the path.
Agents can open a PNG with the Read tool to see the screen. Use short names with letters, digits, `.`, `_`
or `-`.

## Tips

- `ui` prints one line per labelled node. A `*` marks a clickable node. Tap the centre point it shows.
  Flutter exposes its `Semantics` labels as content descriptions, so label widgets to make them testable.
- `text` types ASCII only.
- The boot log is `~/.cache/muki-emu/emu.log` (`MUKI_STATE` moves the lock, log and screenshots together). If `start` fails, read it first.
- Installing over a newer version uses `adb install -r -d`, so an older APK can replace a newer one. App data is kept.
- The screen stays on and the screen timeout is off while the emulator runs. Animations stay on.

## Auto Backup test with bmgr (emulator only)

Proves that `backup_rules.xml` and `data_extraction_rules.xml` carry `user_data.json` and `photos/` and nothing else.
Checked on 2026-12-19 (Android 16 emulator, local transport): the collection, the photo files (same sha256) and the
start of the app after the restore all passed, and the backup held only `app_flutter/user_data.json` and
`app_flutter/photos/`. Never run this on a real phone.

    A='adb -s emulator-5554'
    tools/emu.sh start && tools/emu.sh install
    tools/emu.sh seed <seed.json with "photo":"photos/<id>.webp" on some entries>
    # push photo files into app_flutter/photos with run-as, plus decoy files in catalog/, image_pack/, models/, vectors/
    tools/emu.sh launch; sleep 20; $A shell input keyevent KEYCODE_HOME   # the app must be started, not force-stopped
    $A shell "run-as dev.example.mukihylly sh -c 'cd app_flutter && find . -type f | sort | xargs sha256sum'" > before.sha256
    $A shell settings put secure backup_enabled 1; $A shell bmgr enable true
    $A shell bmgr transport com.android.localtransport/.LocalTransport
    $A shell bmgr backupnow dev.example.mukihylly         # retry once on "Agent error"
    $A shell "su 0 cat /data/data/com.android.localtransport/files/1/_full/dev.example.mukihylly" > full.tar; tar tvf full.tar
    $A uninstall dev.example.mukihylly; $A install -d build/app/outputs/flutter-apk/app-debug.apk   # restores by itself
    $A shell bmgr restore 1 dev.example.mukihylly         # optional explicit restore
    # compare the sha256 list again BEFORE launching: the photo migrator converts a PNG on the next start
    $A shell bmgr transport com.google.android.gms/.backup.BackupTransportService; $A shell bmgr enable false

Not testable here: the real device-transfer between two phones, the Google cloud transport and its 25 MB limit, and
the 24 hour schedule.
