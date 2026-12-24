# Closed testing on Google Play: owner checklist

Goal: put the app in a Closed testing track so friends can install it from Play and give feedback, and meet Google's
rule for new personal accounts before production. Apple is out of scope. Everything below is done by the owner in the
browser or the terminal. Each step is one action.

**The rule.** A personal developer account created after 13 November 2023 cannot publish to production until a closed
test has run with at least **12 testers** who stayed **opted in continuously for 14 days**. Then you apply for
production access in the Play Console (Dashboard), and Google usually answers in 7 days or less. Invited is not enough:
each tester must open the opt-in link, sign in with the Google account on the list, and accept. A tester who opts out
and in again restarts their 14 days. At least 12 must still be opted in on the day you apply. Plan for about 3 weeks
from the first tester to a production decision. (Google's page:
https://support.google.com/googleplay/android-developer/answer/14151465)

## Before you start (once)

1. Make sure the branch with the application ID `no.slob.mukihylly` is merged into `main` and your checkout is on that
   `main`. The ID cannot change after the first upload. Do not upload an AAB built from the old `dev.example.mukihylly`.
2. Finish the developer account: open https://play.google.com/console and complete the identity and phone checks
   Google asks for. A personal account also has to prove it has an Android phone: install the **Play Console** app on the
   phone, sign in as the account owner and follow **Verify**.
3. Make the upload key (password through a hidden macOS dialog, the key goes outside the repo). Use a long password of
   letters and digits only: a backslash would not survive the trip through `android/key.properties`.

       ~/git/mukihylly/tools/release/make_upload_key.sh

4. Back up `~/.config/mukihylly-release/upload-keystore.jks` and its password in your password manager. With Play
   App Signing a lost upload key can be reset through Play support, but it takes days.

## Create the app

5. Open https://play.google.com/console/ , choose your developer account, and press **Create app**.
6. Fill in: App name `Mukihylly: Mug Collector` (see `docs/play/listing.md`), Default language English (United
   States), **App**, **Free**, tick the two declarations (Developer Program Policies, US export laws), press
   **Create app**.
7. On the Dashboard, open **Set up your app** and complete every task. The answers are in `docs/play/console-forms.md`:
   privacy policy URL, app access, ads, content rating, target audience, data safety, government apps, financial
   features, health, app category and contact details. (Paths: Policy and programs > App content; Grow users > Store
   presence > Main store listing.) If it asks whether you are a trader (EU rules): the app is free and non-commercial.
8. Main store listing: paste the English texts from `docs/play/listing.md`, upload
   the icon and feature graphic from `docs/play/graphics`, and phone screenshots from
   `tools/store-art/screenshots.sh` (they land in `preview-shots/store`). Open **Translations** and add Norwegian Bokmål (no-NO).
9. Put your own contact email in the Contact details field (not in the repository).

## Build and upload

This is how the first version went in by hand. Every later one goes out with one command: `docs/release.md`.

10. The first upload is version 0.2.0 (2025). For a later one raise the number after `+` in `pubspec.yaml` (or pass it
    below). Build the signed bundle:

        ~/git/mukihylly/tools/release/build_aab.sh

    Output: `~/git/mukihylly/build/app/outputs/bundle/release/app-release.aab`. The script stops if `android/key.properties`
    is missing, so you cannot upload a debug-signed bundle by mistake.
11. In the Play Console left menu open **Test and release > Testing > Closed testing** (direct from the app page:
    https://play.google.com/console/ then your app, Testing, Closed testing). Open the track
    that is there already, **Closed testing - Alpha** (`alpha` for the release tool). Do not make a new track: the
    testers and the release tool use this one.
12. Press **Create new release**. Accept **Play App Signing** if asked (recommended: Google keeps the app signing key,
    you keep the upload key). Upload `app-release.aab` in "App bundles".
13. Release name: leave the version. Release notes, English and Norwegian:

        <en-US>
        First test version. Browse the catalog, mark the mugs you have and want, try showing a mug to the camera. Please report bugs and ideas.
        </en-US>
        <no-NO>
        Første testversjon. Bla i katalogen, merk av krusene du har og krusene du ønsker deg, og prøv kameraet. Si gjerne fra om feil og ønsker.
        </no-NO>

14. Press **Next**, check the warnings page (a warning about no deobfuscation file or native symbols is fine for now),
    then **Save**.

## Add the testers

15. In the same track open the **Testers** tab. Under **Email lists** press **Create email list**, name it
    `Friends`, and add the Gmail or Google-account addresses of your testers, one per line, or upload a CSV. Use the
    address of the Google account each person uses on their phone's Play Store. Aim for **15 to 20 people**, not 12,
    because some will not opt in or will drop out. (A Google Group address also works as one entry.)
16. Tick the list, then set **Feedback channel** to your contact email or a URL (for example
    https://github.com/kxzl/mukihylly/issues ), and **Save**.
17. Choose the **Countries / regions** tab and add the countries your testers live in (Norway first). Save.
18. Go back to the release and press **Send changes for review** (the wording varies: "Send for review" or "Publish
    to Closed testing"). The first review of a new app can take from a few hours to a few days. Fix and resubmit if
    Google rejects it; the risks are listed in `docs/play/listing.md`.

## Invite the friends

19. When the release shows **Available to testers**, open the **Testers** tab and copy the **opt-in URL** ("Copy link").
    It looks like `https://play.google.com/apps/testing/no.slob.mukihylly`.
20. Send each friend this message with the link:

        Hei! Jeg tester en liten, gratis app for krussamlere. Gjør dette på Android-telefonen:
        1. Åpne denne lenken mens du er logget inn med Google-kontoen din: <opt-in link>
        2. Trykk "Become a tester" / "Bli testbruker".
        3. Trykk på "Download it on Google Play", og installer appen derfra.
        4. Ikke avinstaller og ikke meld deg ut de neste 14 dagene. Det er derfor jeg trenger deg.
        Meld fra hvis noe er rart. Takk!

21. Check the **Testers** tab each day for the first week: it shows how many have opted in. Ask the ones who have not.

## Moving your mugs from the old test app (owner only, once, after step 19)

The new application ID makes a **new app beside the old one**, also named Mukihylly. Nothing moves by itself. Checked
on an emulator on 2026-12-23: a copy from build 2024 opens in the new app with the mugs, notes, values, photos, wishlist
and number of pieces, and the old app's copies in the folder are left as they are.

1. In the **old** app tap **Settings** (Innstillinger), **Keep my mugs safe** (Ta vare på krusene), **Save a copy now**
   (Lagre en kopi nå), and send the file to Google Drive. If it already copies to a folder by itself, tap **Copy to the
   folder now** (Kopier til mappen nå) instead.
2. Install the new app. Get it through the Play test link if you can: a build you install from a file is signed with
   another key, and you must remove it (losing what is in it) before Play can install its own.
3. In the **new** app tap **Settings**, **Keep my mugs safe**, **Bring a copy back** (Hent tilbake en kopi), and choose
   the file `mukihylly-backup-<date>....mkh` with the newest date (in the file picker, open the menu at the top left to
   find Drive or your folder).
4. Tap **Get them back** (Hent dem tilbake), or **Replace** (Erstatt) if you already added a mug in the new app.
5. Check My mugs, one note, one photo and the wishlist. The camera and the mug pictures download again in the new app.
6. If you used the automatic copy: under **Save a copy automatically** tap **Pick a folder** (Velg en mappe) and choose
   the same folder. The new app writes files under its own names.
7. Then remove the old app. The two look alike: press and hold an icon, open **App info**, and remove the one whose
   version is **0.1.0** (the new one is 0.2.0).

## How a tester joins (what they see)

- They open the opt-in link on a device where they are signed in to the Google account on your list, press "Become a
  tester" and then "Download it on Google Play" (or search for the app in Play after a few minutes; it shows "Early
  access" or "Closed test"). The app installs and updates through Play like any other.
- Their phone must run a Play Store-capable Android version that the app supports.
- They can leave on the same opt-in page ("Leave the program"). Ask them not to, until you have applied for production.
- Their feedback goes to the channel you set in step 16; there is also a star rating prompt inside Play for testers
  (private to you in closed testing).

## The 14 days and production

22. Keep **12 or more testers opted in without a break for 14 days**. Releasing new versions to the same track during
    the time is fine and shows activity; testers update through Play. Use Play's pre-launch report (Testing > Pre-launch
    report) to find crashes.
23. After day 14 and with at least 12 opted in, open the **Dashboard**, find **Apply for production** (under "Release
    your app" or "Apply for access to production"), and answer the questions about the test: how you found testers,
    what feedback you got and what you changed. Keep notes during the 14 days (a short list of bugs found and fixed).
24. Wait for Google's answer (usually up to 7 days). When approved, the **Production** page opens: create a production
    release with the same bundle or a newer one, review, and roll out. A production release is reviewed again.

## Notes and traps

- The first upload fixes the application ID. A wrong ID means a new app and a new 14-day test.
- Every upload needs a higher versionCode than the last (the number after `+` in `pubspec.yaml`).
- The app is free. Do not add Play Billing or tips: that makes you a "trader" and shows your address and phone number
  publicly (SPEC, Support). The app has no billing code or permission; sponsoring stays on GitHub (the Play build has no sponsor page).
- Testers on the internal testing track do not count for the 14-day rule; use Closed testing.
- If the account is an organization account (D-U-N-S), the 12-tester rule does not apply. A personal account is
  assumed here.
- Apple and iPhone are not part of this list.
