<div align="center">

<img src="docs/readme/icon.png" width="96" alt="Mukihylly app icon: a mug with a hand-lettered m">

# Mukihylly

**Your mug shelf, drawn in pencil.**<br>
A free app for collectors of Arabia character mugs. Mark what you own, wish for the rest. No account, no limit.

[![Licence: GPL-3.0](https://img.shields.io/badge/licence-GPL--3.0-2f6b3a)](LICENSE)
[![Platform: Android](https://img.shields.io/badge/platform-Android-3ddc84)](#get-it)
[![Built with Flutter](https://img.shields.io/badge/built%20with-Flutter-02569b)](https://flutter.dev)
[![Fan project](https://img.shields.io/badge/fan%20project-unofficial-e0a526)](#a-fan-project)

<img src="docs/readme/hero.png" width="880" alt="Four phone screens: My mugs on wooden boards, the Missing catalog, the overview with the collection value, and the shelf at night">

</div>

## A paper book you can drink tea from

Mukihylly looks like a pencil-drawn pop-up book. Scenery stands up behind the page, mugs sit on wooden shelves,
the bottom bar is a strip of torn paper and the titles are hand-lettered. It is also built to be quick and light: fast to start, smooth with hundreds of mugs and small to download.

<div align="center">
<table>
<tr>
<td align="center"><img src="docs/readme/tabs.gif" width="250" alt="Turning the pages between My mugs, Missing and Overview"><br><sub>Turn the page</sub></td>
<td align="center"><img src="docs/readme/heart.gif" width="250" alt="Tapping a heart adds a mug to the wishlist with a little burst"><br><sub>Tap a heart to wish</sub></td>
<td align="center"><img src="docs/readme/size.gif" width="250" alt="Settings: the text and buttons grow from Normal to Large and Extra large"><br><sub>Make it bigger</sub></td>
</tr>
</table>
</div>

## What it does

<table>
<tr>
<td width="250"><img src="docs/readme/shelf.png" width="230" alt="My mugs: owned mugs standing on wooden boards, one with a badge for three copies"></td>
<td width="630" valign="middle">

### My mugs

Every mug you own stands on a wooden board. Own two or three of the same one? A small badge counts the copies. Add the date you got a mug, what it is worth to you, and a photo of your own. There is no limit on mugs.

</td>
</tr>
<tr>
<td width="630" valign="middle">

### Everything ever made

The catalog lists the mugs with name, year and series. Search by name, filter for what is in the shops, retired, seasonal or limited, and tap the heart on the ones you want. Mug names show in your language where the catalog has them. New mugs arrive without an app update.

</td>
<td width="250"><img src="docs/readme/mug.png" width="230" alt="A mug page with a big pencil mug in front of a birch meadow, the Owned and Wishlist buttons, and the year and series"></td>
</tr>
<tr>
<td width="250"><img src="docs/readme/overview.png" width="230" alt="The overview: a price tag with the rough worth, and counts of mugs owned, copies, wishlist and mugs left"></td>
<td width="630" valign="middle">

### What it is all worth

The overview adds it up: how many mugs, how many copies, what is on the wishlist, how much is left to find and a rough value of the collection. Values are rough guides, not valuations.

</td>
</tr>
<tr>
<td width="630" valign="middle">

### Easy to read, your way

Three sizes for text and buttons, light and dark paper, calm or full motion, and a choice of scenery from a snowy pond to a midsummer night. The app comes in English, Norwegian, Swedish and Finnish.

</td>
<td width="250"><img src="docs/readme/settings.png" width="230" alt="Settings: scenery, light or dark theme, motion, and text and button size"></td>
</tr>
</table>

<div align="center">
<img src="docs/readme/languages.png" width="760" alt="The Missing catalog in Norwegian, Swedish and Finnish">
</div>

### Point the camera at a mug

Found one at a flea market? Hold the camera next to the side of the mug. The app suggests the matching catalog mug,
with its price when the catalog has one, and tells you if you already own it. You confirm before anything is added.
The matching runs on your phone.

### Private by design

Your mugs and photos stay on your phone. No account, no ads, no tracking. Save a copy and get your mugs back
on a new phone when you want to.

## Get it

- **Google Play:** a closed test is coming soon. Watch this repo.
- **Build from source:** see [Build and test](#build-and-test). Flutter 3.50.1 and the Android SDK.

**iPhone:** an iPhone version is in the works. It runs from the same code base and already builds in the iOS
simulator. Publishing on the App Store costs 99 USD a year for the Apple Developer Program, so the iPhone version
needs sponsors to cover that fee. See [Support](#support).

## A fan project

This is an unofficial fan app. It is not affiliated with or endorsed by Moomin Characters Oy or Arabia/Fiskars. Moomin
is a trademark of Moomin Characters Oy. The app uses no Moomin logo and no Moomin name in its own name, icon or
interface. Mug pictures belong to their owners; if you own a picture and want it removed, open an issue at
https://github.com/kxzl/mukihylly/issues. The app has no ads, no purchases and no paid features.

The pictures on this page come from the invented sample catalog and the app's own pencil art. They show no real mug.

## Status

Early. See `docs/SPEC.md` for what the app should do, and the open issues for what is next.

## Stack

- Flutter 3.50.1 (Dart 3.14), Android and iPhone from one code base (Android is built first)
- Catalog: a JSON file loaded from a configurable URL and cached on the device; a bundled sample in
  `assets/catalog/sample.json`
- Few dependencies on purpose: the app must start in under 1.5 s and stay small (`docs/SPEC.md`, section 3)

## Build and test

You need the Flutter SDK (3.50.1). For Android builds: the Android SDK with a JDK 17 or newer. For iPhone builds: a Mac
with Xcode.

    flutter pub get
    flutter analyze
    flutter test
    flutter run                     # a connected device or an emulator
    flutter build apk --debug

Release size: the target is the arm64 download size under 15 MB, measured with `bundletool` on `flutter build appbundle`
(`docs/SPEC.md`, section 3). `flutter build apk --release --split-per-abi` gives the APK sizes, for information. Start a
release build on a phone before you trust it: R8 can break ML Kit.

The Android application id is `no.slob.mukihylly` (`applicationId` and `namespace` in `android/app/build.gradle.kts`, the
Kotlin package of `MainActivity.kt`, and the method channel names). It is permanent once the app is on Google Play.

### Release build for Google Play

`tools/release/make_upload_key.sh` creates the upload key outside the repository and writes `android/key.properties`
(gitignored). `tools/release/build_aab.sh [versionName versionCode]` builds the signed bundle with the release
defines. Without `android/key.properties` the release build is signed with the debug key, so contributors can still
build; Google Play rejects such a bundle. The steps for the closed test are in `docs/play/closed-testing.md`; the store
texts and form answers are in `docs/play/`.

Config at build time:

    flutter run --dart-define=CATALOG_URL=https://example.org/catalog.json

Every pull request must pass `flutter analyze`, `flutter test` and `flutter build apk --debug`.

To look at the screens in a browser without a phone, see `docs/preview.md`. The pictures on this page are made by
`tools/readme/`.

## Removing a picture

On a complaint, the maintainer drops the mug's `image` entry from the catalog and publishes a new catalog (new
`version`, new SHA-256 in `manifest.json`). Phones fetch it on their daily check or from Settings, and the mug then
shows its no-picture state. Then the pack is rebuilt without the file. For a quick stop of all pictures, set
`images_enabled: false` in `manifest.json`. The steps are in `docs/SPEC.md`, section 4, "Removing a picture".

## Contribute a mug photo

Do you own an Arabia mug? A good photo of it helps everyone. The catalog pictures come from shops, and a shop can take
a picture down at any time. A clear photo from a collector is a safety net: it can stand in for a missing picture, or
replace a weak one, with your name on it: in the list below and in the catalog data now, and as "Photo: your
name" on the mug page and the Thanks page from a coming app version. Nothing goes in automatically: the maintainer looks at every photo first.

How to shoot it (the full guide is in [`docs/contributing/photos.md`](docs/contributing/photos.md)):

- Daylight by a window, no flash.
- A plain white or light grey background, with no pattern and no fold.
- Straight on, the side with the print towards the camera.
- The whole mug, with some empty background round it, and nothing else in the frame.
- No watermark, no text, no filter. At least 1500 px on the short side.

Then [**send your photo with the form**](https://github.com/kxzl/mukihylly/issues/new?template=mug-photo.yml): drag the
photo in, say which mug it is, give the name or nick you want shown, and tick the licence box. You need a free GitHub
account and no other skills. You keep your copyright and license the photo under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); you can ask for it to be removed at any time.

### Thank you, photographers

<!-- photographers:start -->
No contributed photos yet. Yours could be the first.
<!-- photographers:end -->

## Contributing

Contributions are welcome: bug reports, catalog corrections, translations and code.

- Open an issue or a pull request on GitHub: <https://github.com/kxzl/mukihylly>.
- Have a mug on your shelf? [Contribute a photo of it](#contribute-a-mug-photo).
- The maintainer keeps the source of truth on a private Forgejo server and syncs it to GitHub. Accepted pull requests are
  merged there and appear on GitHub with the next sync.
- Read `AGENTS.md` (rules for automated workers, and good rules for people too) and `docs/SPEC.md` first.

## Privacy

No account, no ads, no analytics. The app sends nothing about you or your collection. Read the full policy (including
what Google's ML Kit component does) in [`docs/privacy.md`](docs/privacy.md).

## Support

The app is free and has no ads or purchases. If you want to help, you can support the project through
[GitHub Sponsors](https://github.com/sponsors/kxzl) (the Sponsor button on this repo). Donations are entirely
optional and never unlock anything in the app.

What the money covers:

- **The iPhone version.** Apple charges 99 USD a year to publish on the App Store. Sponsors make the iPhone app
  possible.
- **Google Play** (a one-time fee, already paid) and the hosting for the catalog and pictures.

## Thank you, sponsors

<!-- sponsors:start -->
Mukihylly is free. Sponsors cover the store fees and the hosting. Thank you!

No sponsors yet. You could be the first.

[Become a sponsor](https://github.com/sponsors/kxzl). Sponsoring unlocks nothing in the app.
<!-- sponsors:end -->

## Licence

The code is licensed under the GNU General Public License v3.0 (`LICENSE`), with one additional permission under its
section 7: it may be combined with the Google libraries the app uses and passed on (`LICENSE-EXCEPTION.md`). The
licence covers the code only; mug pictures, Moomin names and artwork belong to their owners and are not covered.
Photos that collectors contribute stay theirs and are licensed under CC BY 4.0, with the photographer's credit.
That licence covers the photo only, not the mug's design or the Moomin artwork on it.

The app's own drawings are not under the GPL: the scenes, pets, icons, app icon and store graphics, including the
pictures on this page. Copyright stays with the project, all rights reserved, no reuse without permission. Building and
running the app from this repository is allowed. This covers the picture files (`assets/scenes`, `assets/ui`,
`assets/props`, `tools/app-icon`, `tools/scenes/pack-src`, `docs/play/graphics`, `docs/readme`, and the launcher icons
under `android/` and `ios/`) and the drawings that the code paints, such as the pets; the code itself stays GPL-3.0.
The fonts in `assets/fonts` are not ours and keep their own licence (SIL Open Font License).
