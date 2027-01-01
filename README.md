<div align="center">

<img src="docs/readme/icon.png" width="96" alt="The Mukihylly app icon: a mug with a hand-drawn m">

# Mukihylly

**Your mug collection on a paper shelf.**

A free app for people who collect Arabia character mugs.<br>
See which mugs you have, which are missing, and what your own values add up to.

<picture><source media="(max-width: 600px)" srcset="docs/readme/hero-small.webp"><img src="docs/readme/hero.webp" width="880" alt="Mukihylly on phones: the shelf My mugs under a harbour scene, and the same shelf at night under northern lights. On a wide screen also a series with two missing mugs, and the page of one mug."></picture>

No account. No ads. Nothing to buy. In English, Norwegian, Swedish and Finnish.

</div>

## Get it

<!-- The one place for the Google Play links. When the app is open to everyone, replace the test steps with the store link. -->
**Help test it on Google Play.** You need an Android phone, and a Google Play account set to Norway for now.

1. [Join the test group](https://groups.google.com/g/mukihylly-testers) with the Google account you use in the Play Store.
2. [Open the test page](https://play.google.com/apps/testing/no.slob.mukihylly) and press "Become a tester".
3. Follow the link to Google Play on that page and install the app.

Please keep the app and stay a tester for at least 14 days. Google asks for that before the app can open to everyone.
Tell us what is odd, difficult or missing: [open an issue](https://github.com/kxzl/mukihylly/issues), or write to
roman@slob.no.

[What is new in each version](CHANGELOG.md).

The app is for Android phones. An iPhone version is planned. Developers can [build it](#build-and-test) today.

## Turn the page

The app is a small pop-up book, drawn in pencil. My mugs, Missing and Overview are pages you turn with one tap.

<div align="center">
<table>
<tr>
<td align="center" valign="top"><picture><source media="(prefers-reduced-motion: reduce)" srcset="docs/readme/shelf.webp"><img src="docs/readme/turn.webp" width="270" alt="Animation: a finger taps the tabs, and the paper page turns from My mugs to Missing, to Overview and back"></picture><br><sub>One tap turns the page</sub></td>
<td align="center" valign="top"><picture><source media="(prefers-reduced-motion: reduce)" srcset="docs/readme/scenes-still.webp"><img src="docs/readme/scenes.webp" width="270" alt="Animation: the scene above the shelf changes from a harbour morning to midsummer, a bonfire, a starry night, northern lights and snow"></picture><br><sub>The scene follows the season</sub></td>
</tr>
</table>
</div>

## Show a mug to the camera

At a flea market and not sure if you have that one? Hold your phone in front of it. The app
shows the three likeliest mugs and says which you already have. You tap the right one, and nothing is added before you
do. The camera needs one download first. After that it works on your phone, and your pictures are not sent anywhere.

<div align="center">
<table>
<tr>
<td align="center" valign="top"><picture><source media="(prefers-reduced-motion: reduce)" srcset="docs/readme/camera.webp"><img src="docs/readme/add.webp" width="270" alt="Animation: Add a mug, then the camera, a picture of a mug, the pick, and the new mug stands on the shelf"></picture><br><sub>From the table to the shelf</sub></td>
<td align="center" valign="top"><img src="docs/readme/camera.webp" width="270" alt="The camera suggests which mug it is, with the catalog picture, the name and the year, and you decide"><br><sub>You always decide</sub></td>
</tr>
</table>
</div>

No camera needed: you can also find a mug by its name or year.

## See what is missing

Open a series to see the mugs you have and the gaps between them. Tap a gap when you find that mug, or put it on your
wishlist.

<div align="center">
<table>
<tr>
<td align="center" valign="top"><picture><source media="(prefers-reduced-motion: reduce)" srcset="docs/readme/series.webp"><img src="docs/readme/fill.webp" width="270" alt="Animation: two missing mugs in a series are tapped and marked I have it, until the series is full"></picture><br><sub>Fill the gaps</sub></td>
<td align="center" valign="top"><img src="docs/readme/missing.webp" width="270" alt="The page Missing: a list of mugs you do not have, each with a heart for the wishlist"><br><sub>The heart means: I want it</sub></td>
</tr>
</table>
</div>

## Remember more than the name

Write down when you got a mug, what it is worth to you and a note. Add your own photo, and count your extra copies.
Overview adds it all up. The values are the ones you type in. The app shows no prices of its own.

<div align="center">
<table>
<tr>
<td align="center" valign="top"><img src="docs/readme/mug.webp" width="270" alt="The page of one mug: You have this mug, how many, what it is worth, and the note A present from grandma"><br><sub>A mug and its story</sub></td>
<td align="center" valign="top"><img src="docs/readme/overview.webp" width="270" alt="Overview: the total of your own values, and how many mugs you own, want and miss"><br><sub>The whole collection</sub></td>
</tr>
</table>
</div>

## Easy to read

Three text sizes, light or dark, and less motion if you like it calm. Every button says what it does.

<div align="center">
<table>
<tr>
<td align="center" valign="top"><img src="docs/readme/settings.webp" width="270" alt="Settings in normal size: text size, language and the other choices"><br><sub>Normal</sub></td>
<td align="center" valign="top"><img src="docs/readme/settings-large.webp" width="270" alt="The same Settings in extra large: bigger words and bigger buttons"><br><sub>Extra large</sub></td>
</tr>
</table>
</div>

<div align="center">
<img src="docs/readme/languages.webp" width="800" alt="My mugs in Norwegian, Swedish and Finnish, each with another scene: a snowy yard, midsummer and a kitchen table"><br>
<sub>Norsk, svenska, suomi</sub>
</div>

## Your mugs stay yours

Your mugs, notes and photos are kept on your phone. The developer cannot see them. Save a copy when you want, and get
your mugs back on a new phone.

The app has no analytics of its own. Google's ML Kit, which cuts the mug out of a picture, can send diagnostics to
Google, but not your photos or your collection. The full story is in the [privacy policy](docs/privacy.md).

## Do you have a good photo of a mug?

The catalog pictures come from shops and collector sites, and they can be taken down at any time. Your photo can stand
in for a missing picture or replace a weak one. Your name goes with it: in the list below and in the catalog data now, and in
the app from a coming version. The maintainer looks at every photo first.

How to shoot it (the full guide is in [`docs/contributing/photos.md`](docs/contributing/photos.md)):

- Daylight by a window, no flash.
- A plain white or light grey background, with no pattern and no fold.
- Straight on, the side with the print towards the camera.
- The whole mug, with some empty background round it, and nothing else in the frame.
- No watermark, no text, no filter. At least 1500 px on the short side.

Then [**send your photo with the form**](https://github.com/kxzl/mukihylly/issues/new?template=mug-photo.yml): drag the
photo in, say which mug it is, give the name or nick you want shown, and tick the licence box. You need a free GitHub
account. You keep your copyright and license the photo under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); you can ask for it to be removed at any time.

### Thank you, photographers

<!-- photographers:start -->
No contributed photos yet. Yours could be the first.
<!-- photographers:end -->

## A fan project

Mukihylly is an unofficial fan app. It is not affiliated with or endorsed by Moomin Characters Oy or Arabia/Fiskars.
Moomin is a trademark of Moomin Characters Oy. The app uses no Moomin logo, and no Moomin name in its own name, icon or
interface.

Mug pictures in the app belong to their owners. **Is one of them yours, and you want it removed?**
[Open an issue](https://github.com/kxzl/mukihylly/issues) and it is taken out of the catalog. Phones get the change
at their next daily check, with no new app version. The steps are in [`docs/SPEC.md`](docs/SPEC.md), "Removing a picture".

The mugs on this page are invented. No real mug is shown.

## Support

The app is free. If you want to help, you can sponsor it.

<a href="https://github.com/sponsors/kxzl"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/readme/sponsor-dark.webp"><img src="docs/readme/sponsor.webp" height="60" alt="Become a sponsor on GitHub"></picture></a>

The money covers the hosting of the catalog and pictures, and the 99 USD a year that Apple asks for an iPhone version.

### Thank you, sponsors

<!-- sponsors:start -->
Mukihylly is free. Sponsors cover the store fees and the hosting. Thank you!

No sponsors yet. You could be the first.

[Become a sponsor](https://github.com/sponsors/kxzl). Sponsoring unlocks nothing in the app.
<!-- sponsors:end -->

---

## For developers

Mukihylly is a Flutter app with few dependencies on purpose. It should start fast, scroll well with 500 mugs and be small
to download.

- The catalog is a JSON file. The app loads it from an address set at build time and keeps it on the phone.
- The camera match runs on the phone, with a small model that is downloaded when it is needed.
- The scenes are layers of paper that slide as you scroll. The rules for the look are in the
  [style guide](docs/design/style-guide.md).
- What the app should do, and why: [`docs/SPEC.md`](docs/SPEC.md).

### Build and test

You need Flutter 3.50.1. For Android also the Android SDK and JDK 17 or newer, for iPhone a Mac with Xcode.

    flutter pub get
    flutter analyze
    flutter test
    flutter run                     # a connected device or an emulator
    flutter build apk --debug

Your own build shows a few invented sample mugs. For another catalog, name its address:

    flutter run --dart-define=CATALOG_URL=https://example.org/manifest.json

The Android application id is `no.slob.mukihylly`. It is permanent once the app is on Google Play.

- [Screens in a browser, without a phone](docs/preview.md)
- [Release builds and app size](docs/building.md)
- [How the pictures on this page are made](tools/readme/README.md)

### Contributing

Bug reports, catalog corrections, translations and code are welcome:
[open an issue](https://github.com/kxzl/mukihylly/issues) or a pull request.

- Read [`AGENTS.md`](AGENTS.md) first. The rules are for automated workers, and good for people too.
- Every pull request must pass `flutter analyze`, `flutter test` and `flutter build apk --debug`.
- The main copy of the code is on a private server and is synced to GitHub. An accepted pull request is merged there and
  shows up here with the next sync.

## Licence

The code is licensed under the GNU General Public License v3.0 ([`LICENSE`](LICENSE)), with one additional permission under its
section 7: it may be combined with the Google libraries the app uses and passed on ([`LICENSE-EXCEPTION.md`](LICENSE-EXCEPTION.md)). The
licence covers the code only; mug pictures, Moomin names and artwork belong to their owners and are not covered.
Photos that collectors contribute stay theirs and are licensed under CC BY 4.0, with the photographer's credit.
That licence covers the photo only, not the mug's design or the Moomin artwork on it.

The app's own drawings are not under the GPL: the scenes, pets, icons, app icon and store graphics, including the
pictures on this page. Copyright stays with the project, all rights reserved, no reuse without permission. Building and
running the app from this repository is allowed. This covers the picture files (`assets/scenes`, `assets/ui`,
`assets/props`, `tools/app-icon`, `tools/scenes/pack-src`, `docs/play/graphics`, `docs/readme`, and the launcher icons
under `android/` and `ios/`) and the drawings that the code paints, such as the pets; the code itself stays GPL-3.0.
The fonts in `assets/fonts` are not ours and keep their own licence (SIL Open Font License).
