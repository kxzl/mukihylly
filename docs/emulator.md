# Android emulator for testing the app

`tools/emu.sh` boots a headless Android emulator and drives the Mukihylly app through adb. A human or an agent
can use it. It runs on the Linux desktop only.

## One-time setup

The SDK and the AVD are already set up on the desktop:

- Emulator 37.3.10 and system image `system-images;android-36;google_apis;x86_64`, in the Android SDK at
  `$HOME/opt/android-sdk`.
- AVD `muki`: Pixel 7 profile, 2048 MB RAM, 4 GB data partition.
- GPU: `-gpu host` (the real GPU, works headless). Override with `MUKI_GPU=<mode>`. Do not use `swiftshader_indirect`, `swiftshader`, `swangle_indirect` or `guest` on emulator 37.3.10: the host gfxstream renderer crashes (SIGSEGV at start, or SIGILL in the GLES decoder on the first Flutter frame).

The emulator needs hardware virtualisation. On the AMD desktop, enable **SVM Mode** in the BIOS and reboot.
Then check that `/dev/kvm` exists and that your user can use it:

    tools/emu.sh check

If `check` prints `No /dev/kvm: enable SVM Mode in BIOS (AMD) and reboot`, the BIOS step is still open.

## Daily use

    tools/emu.sh check            # SDK, /dev/kvm, AVD and app id
    tools/emu.sh start            # boot headless, up to 180 s
    tools/emu.sh install          # flutter build apk --debug, then adb install -r
    tools/emu.sh launch           # start the app
    tools/emu.sh ui               # list on-screen labels with their tap points
    tools/emu.sh tap 540 1200
    tools/emu.sh swipe 540 1600 540 600 300
    tools/emu.sh text "hello"
    tools/emu.sh key KEYCODE_ENTER
    tools/emu.sh back
    tools/emu.sh shot home        # writes /tmp/muki-shots/home.png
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

Only one agent or person may drive the emulator at once. Every command that touches the device takes
`/tmp/muki-emu.lock`. If another run holds it, your command waits up to 120 s and then stops with
`busy: another agent is driving the emulator`. Wait and retry. `check` and `status` never lock.

`install` builds the APK before it takes the lock, so a long build does not block others.

## Screenshots

`shot <name>` saves `/tmp/muki-shots/<name>.png` and prints the path. Set `MUKI_SHOTS` to change the folder.
Agents can open a PNG with the Read tool to see the screen. Use short names with letters, digits, `.`, `_`
or `-`.

## Tips

- `ui` prints one line per labelled node. A `*` marks a clickable node. Tap the centre point it shows.
  Flutter exposes its `Semantics` labels as content descriptions, so label widgets to make them testable.
- `text` types ASCII only.
- The boot log is `/tmp/muki-emu.log`. If `start` fails, read it first.
- The screen stays on and the screen timeout is off while the emulator runs. Animations stay on.
