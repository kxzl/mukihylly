# Play Console form answers

Answers for the forms in Play Console, "Policy and programs" and "Grow users > Store presence". Checked against the
code and the built bundle (0.2.0, 2025) on 2026-12-23. If a feature changes (an account, ads, analytics, tips), redo this page and
`docs/privacy.md` in the same pull request.

## App content > Privacy policy

URL: https://github.com/kxzl/mukihylly/blob/main/docs/privacy.md

## App content > App access

"All functionality is available without special access." (no login, no accounts).

## App content > Ads

"No, my app does not contain ads."

## App content > Content rating (IARC questionnaire)

Category: "Utility, Productivity, Communication, or Other" (a catalog tool; not a game, not a social app).

| Question | Answer |
|---|---|
| Violence, blood, fear | No |
| Sexual content, nudity | No |
| Profanity or crude humor | No |
| Controlled substances (drugs, alcohol, tobacco) | No |
| Gambling or simulated gambling | No |
| User-generated content or user-to-user interaction (chat, sharing with other users) | No. A copy goes where the user sends it (share sheet) or into a folder the user picks; the app has no user-to-user feature. |
| Shares the user's location | No |
| Digital purchases | No (the app has no billing code and no billing permission; see "GitHub Sponsors" below; the Play build has no sponsor link) |
| Web browsing or an unrestricted internet browser | No (links open in the phone's own browser) |

Expected result: IARC 3+ / PEGI 3 / Everyone. Save the questionnaire, then check the certificate shows no surprise.

## App content > Target audience and content

- Target age group: **18 and over** only (adult collectors). Choosing 13+ or any group under 13 pulls the app into the
  Families policy, which needs more (no unneeded permissions, certified ad SDKs, no ML Kit identifiers unless
  declared). 18+ keeps the app out of it.
- If Play asks whether the app or listing might appeal to children: the honest facts are that the app has its own drawn
  scenes and pet animals (also seen in screenshots), and the catalog mugs show characters that children know. It is
  made for adult collectors. **Answer Yes** (it could appeal to them) and accept the "not designed for children" note if
  Play offers it; keep the target age at 18 and over and the listing text adult (collection, value, backup). If review
  still finds the drawings or screenshots aimed at children, Google says to remove those elements or to include child age
  groups and follow the Families policy (https://support.google.com/googleplay/android-developer/answer/9867159).
  The exact wording of the question in the console was not checked.
- Not a news app, not a COVID-19 app, no government app, no financial features, no health features.

## App content > Data safety

Declare what ML Kit's Play services component does (see `docs/privacy.md`, "Google ML Kit"). Google states that the
SDK collects device or other IDs and diagnostics for analytics, does not share them with third parties, and encrypts
them in transit (https://developers.google.com/ml-kit/android-data-disclosure). The developer answers for it.

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | Yes (only because of ML Kit, below) |
| Is all of the user data collected by your app encrypted in transit? | Yes |
| Do you provide a way for users to request that their data is deleted? | No. Nothing is stored on a server by the developer. (Select "No" and explain: the developer receives no data; the ML Kit diagnostics are Google's, per-installation, and reset when the app is uninstalled.) |
| Account creation | None |
| Data type: Device or other IDs | Collected: Yes. Shared: No. Processed ephemerally: No. Required (users cannot turn it off). Purpose: Analytics. |
| Data type: App info and performance, Diagnostics | Collected: Yes. Shared: No. Not ephemeral. Required. Purpose: Analytics. |
| Data type: App info and performance, Crash logs | No. The app has no crash reporter. |
| Location, personal info, financial info, health, messages, photos and videos, audio, files and docs, calendar, contacts, web history | **Not collected.** Photos stay on the device and are not sent anywhere (on-device processing is not "collection"). |
| Data shared with third parties | None. The catalog host (Cloudflare R2) only sees a normal web request; it is not data the app collects or sends about the user. |

Notes for the owner:

- If you would rather answer "No data collected", do it only after the telemetry check on a phone shows nothing leaves
  the app (see `docs/privacy.md`, "How to check"). The Play services side of ML Kit is Google's and cannot be switched
  off from the app, so the conservative answer above is the one this page uses.
- The "Photos and videos" type stays "not collected": the camera feeds an on-device matcher and the photos are stored
  only in the app's own folder (and in Android Auto Backup to the user's own Google account if the user has backup on;
  Google's own backup of the user's data is not collection by the developer).
- A copy the user saves or sends (share sheet, or the folder for the automatic copy) is made on the user's own action
  and goes to a place they choose. The developer gets nothing, so "Files and docs" stays "not collected".
- "Send feedback" only opens the user's e-mail app or browser with the app version, Android version, phone model, app
  language and text size filled in. The app sends nothing; the user reads it and sends it (or not) in that other app, so
  the answers above stay as they are. With GitHub the details are in the address the browser opens.
- The app uses the Google Play in-app review API for the one-time rating prompt (see `docs/privacy.md`, "Google Play rating prompt"). Google says this does not by itself add collected data types for the developer, so the answers above stay as they are.
- The Data safety form can be changed later without a new app release, but it is checked against the app in review.

## App content > Government apps, Financial features, Health, News

All "No" / "Not applicable".

## App content > Advertising ID

"No, my app does not use the advertising ID." Android 13 and newer asks for the AD_ID permission when you target API
33+: the app declares none (`play-services-ads` is not in the app; ML Kit does not add it). Verify in the Play Console
"App bundle explorer" and in the pre-launch report after the first upload.

Permissions in the bundle (checked): INTERNET, CAMERA (optional hardware), ACCESS_NETWORK_STATE, and Android's own
receiver permission of the app. No microphone, storage, location or advertising ID permission.

## GitHub Sponsors (left out of the Play build)

`tools/release/build_aab.sh` builds with `MUKI_SPONSORS=false`: the Play version has no sponsor row, button, page or
text, and does not download the sponsor list. Google's Payments policy says apps may not lead users to another way of
paying (https://support.google.com/googleplay/android-developer/answer/9858738), and Google rejected another open
source app (AnkiDroid) in August 2026 over a donation link
(https://github.com/ankidroid/Anki-Android/issues/21656). The link to the source code stays, because the licence needs
it. Sponsoring stays on GitHub, so the repository page it opens does show GitHub's own Sponsor button and the README's
sponsor part.

## Store assets made with AI

Play asks for each store picture whether it was made or edited with AI
(https://support.google.com/googleplay/android-developer/answer/17262077). The icon, feature graphic and screenshots are
drawn by the repository's own scripts and the app itself, and that code was written with AI tools. The page does not say
whether that counts. Ticking the box is the careful answer; the picture then gets an AI label.

## Store settings > App category and contact details

- Category: Lifestyle (tag "Collecting" if offered).
- Email: roman@slob.no; website https://github.com/kxzl/mukihylly ; no phone number.

## Pricing and distribution

- Free. Countries: all you want; start with the Nordic countries for the closed test. Contains ads: No.
- Declarations: no export-restricted features beyond standard HTTPS; follows US export laws (tick).

## Closed testing track

- Countries/regions: select all the testers' countries. Release notes per language, see `docs/play/closed-testing.md`.
