# Mukihylly privacy policy

Last updated: 2027-01-01. Applies to the Android app Mukihylly (a free, open source, unofficial fan app for
collectors of Arabia character mugs). The developer is **Roman Slobodchikov**. The code is at https://github.com/kxzl/mukihylly . This text is in English; the
same facts hold in every language of the app.

## In short

- No account, no sign-in, no ads, no tracking, no purchases. The app has no analytics of its own; Google's ML Kit
  sends some diagnostics to Google (see "Google ML Kit").
- The developer receives nothing about you: not your collection, notes or photos. Google receives the ML Kit
  diagnostics described below.
- Your collection and photos stay on your phone unless you save a copy, choose a folder for copies, or have Android
  backup on.
- The app downloads public files (the catalog, mug pictures, extra scenes, what the
  camera needs to recognise mugs; the version from GitHub also fetches the list of public sponsors). A web server always sees the IP address of the phone that asks. That is the only
  network traffic the app starts itself, apart from the Google components described under "Google ML Kit" and "Google
  Play rating prompt" below.

## What the app stores on your phone

Your marks (owned, wishlist), notes, values, dates, number of copies, the photos you take of your own mugs, your
settings, what the camera has learned from mugs you confirmed (numbers, no pictures), and earlier collections that a
copy replaced (kept at least 30 days) are stored in the app's private folder on the phone. The developer never receives
them. Uninstalling the app deletes them, unless you made a backup (see below).

## What the app downloads

The app fetches public files from a static file host on Cloudflare R2
(`pub-994b1d3903304ab98c3edb280b77effa.r2.dev`), over an encrypted connection (https) only: the list of files
(`manifest.json`), the catalog, mug pictures, extra scenes and the two files the camera needs to recognise mugs. The
version from GitHub also fetches the names of public sponsors, shown in the app; the Google Play version does not. Cloudflare, like any web host, sees the IP address and the time of each
request and may keep ordinary server logs under its own privacy policy (https://www.cloudflare.com/privacypolicy/).
The app sends no identifier, no account and no cookie with those requests. Each request carries only ordinary web
headers, among them the name of the web client of the app's programming language (Dart) and its version. The developer
reads no logs of them. After a check that worked, the app checks for a new catalog again at most once a day, or when
you tap **Check for new mugs** in Settings. If you have downloaded what the camera needs, its matching file updates by
itself. Links on the About screen open in your phone's browser; from there the website you open applies its own policy. The
e-mail button on that screen opens your own e-mail app with our address and the app's version as the subject.
**Send feedback** (in Settings and on About) opens, as you choose, an e-mail to us in your e-mail app or a new public
report on GitHub in your browser. It fills in the app's version and build, the Android version, the maker and model of
the phone, and the app's language and text size; you see all of it and can change or delete it. With GitHub, these
details are part of the address the browser opens, so GitHub receives them when the page loads, also if you do not send
the report. Nothing about you or your mugs is filled in, and we get nothing until you send it. The
Google Play version has no sponsor page. The version from GitHub has one, with a **Become a sponsor** button (GitHub
Sponsors) that opens in the browser too.

## Camera and photos

The camera is used only when you show a mug to it or photograph one. Camera pictures are processed on the phone: the matcher
that suggests which mug you hold runs on the phone, and photos are never uploaded. A photo you choose to keep is
saved in the app's private folder. You can delete it from the mug. When you press "Share my picture" on a mug, the app
makes a new picture file from your photo alone and hands it to the app you choose on your phone; nothing goes to the
developer. A photo you pick from the gallery is copied to the app's temporary folder while the app uses it, and that copy
is then deleted. A copy of your collection that you pick to bring back also goes through the temporary folder, and is
deleted from it after use, whether you brought it back or not. If the app is closed before it gets that far, it is deleted
the next time the app starts. The app asks for the camera permission only. It also reads whether the network connection
may cost money, to ask you before a download; Android allows that without a question. It does not ask for the microphone,
your location, your contacts or access to your storage. It reads a file or a folder only when you pick it in the phone's
own file picker.

## Backups

- **Copies you make.** "Save a copy now" and the automatic copy to a folder create a file with your mugs, notes,
  values, settings, photos and what the camera has learned. It stays where you put it: on the phone, or in a folder or app you pick (for example a cloud drive app that
  you already use). The app itself never signs in to any cloud and never sees an account or a token. The copy
  is not encrypted. Keep it where you trust.
- **Android Auto Backup.** The app allows Android's own backup. If Auto Backup is on in your phone's settings, Android
  copies your collection file, earlier collections the app has set aside, and your photos (and nothing else of the app) to your own Google account, and may
  move them to a new phone you set up. That is Google's service under your Google account and Google's privacy policy;
  the developer cannot see it. You can turn it off in the phone's settings, or in Settings > Google > Backup.

## Google ML Kit

The app uses Google ML Kit Subject Segmentation to cut a mug out of a photo. On Android this runs through Google Play
services, and the model is downloaded and kept by Google Play services on the phone.

Google documents that ML Kit sends usage and performance data to Google for diagnostics and analytics: device
information (maker, model, operating system version), app information (package name and version), performance
metrics, API settings, input and output sizes, event types, error codes, and per-installation identifiers (plus a
device identifier for features that run through Google Play services). Google says the data is encrypted in transit
and is not shared with third parties. It does not include your photos or your collection. Google's description:
https://developers.google.com/ml-kit/android-data-disclosure and https://developers.google.com/ml-kit/terms#privacy .

What this app does about it:

- The app includes the Google "data transport" component that ML Kit uses to upload those events. The app removes
  that component's upload services in its Android manifest (`android/app/src/main/AndroidManifest.xml`), so the app
  process does not schedule uploads of ML Kit events.
- The part of ML Kit that runs inside Google Play services is controlled by Google and cannot be switched off from the
  app. Because of that, the app's Google Play data safety form declares device or other IDs and diagnostics as
  collected for analytics, not shared.
- Google Play itself also handles installs and (if you rate the app from inside it) reviews, under Google's policy.

## Google Play rating prompt

The app may show Google Play's in-app review dialog once. It is asked once, after you have used the app for 14 days or
you own 10 mugs. Google Play services provides the dialog, and Google handles it under Google's privacy policy
(https://policies.google.com/privacy). Google decides whether to show it at all.

The app itself sends nothing for this. It never learns whether you rated the app or what you rated.

## Children

The app is made for adult collectors and is not aimed at children. The developer collects no personal data. See "Google ML Kit" for what Google gets.

## Your choices and rights

The app gives the developer no data about you. What you send yourself (e-mail, an issue, sponsoring) is used for that
only. An automatic helper with AI (Anthropic's Claude) reads and answers reports on GitHub, so their text is sent to
Anthropic; the app itself sends nothing there. Sponsors who choose to be public are listed by name in the repository and in the version from GitHub (not in the
Google Play version). To
remove what is on the phone, delete a photo or a mug mark in the app, or uninstall the app. To remove cloud copies, delete
the copies you made, and the Android backup in your Google account.

## Changes and contact

If the app changes how it handles data, this page changes first and the date above changes with it. Every version of
this page is in the public repository's history. Questions, picture removal requests and bug reports: open an issue at
https://github.com/kxzl/mukihylly/issues , or write to roman@slob.no.

## How to check this (for people who want to)

The app is open source. Build it from the repository, or watch the network traffic of the installed app with a packet
capture such as PCAPdroid, filtered to Mukihylly. The app does not use the phone's proxy setting, so a proxy will not
show its traffic. The app itself talks only to the catalog host above; Google Play services may talk to Google.
