# Mukihylly: product spec (draft 3)

## 1. Summary

A free app for collectors of Arabia character mugs (the Finnish maker, popular in Norway). Users browse a catalog of
all mugs ever made, mark each one as owned or on the wishlist, note what it is worth and how many copies they have,
and take a clean photo of their own mug. To add a mug fast, the user points the camera at the side of a mug and the app suggests the matching catalog mug, with its suggested price when the catalog has one. The match runs on the device. The app never scans the base of a mug. The app has no mug limit and no account. It is built with Flutter for Android and iPhone from one code base, with a simple, playful, flat look of its own. It must be very fast, responsive and light.

All user data and photos stay on the device. The user can export a backup file and import it again. The catalog (names,
years, series, edition, a rough value range) is a JSON file the maintainer writes by hand and hosts as static files.
The app ships a snapshot of it and refreshes it in the background. Catalog pictures are an optional image pack the user
downloads, not part of the APK. There is no in-app tip or purchase; support goes through GitHub Sponsors (section 4, Support).

The app is fan-made and unofficial. It uses no licensed Moomin art and no Moomin names in its own name, icon, store
title, interface or theme names. The exceptions are the catalog, which uses the real mug names and the mug pictures,
and the About notice, which names the rights holders (section 4, Fan app safeguards).

## 2. Requirements

MUST means it is in the first version. NICE means optional or later.

| Mark | Requirement |
|---|---|
| MUST | Track mugs: browse a catalog, search by name |
| MUST | Totally free, no mug limit, no account. No functionality is ever locked |
| MUST | Owned and wishlist marks on every mug, shown on the list and the detail screen |
| MUST | "Missing" view: all mugs ever made, with filters (in shops now, retired, seasonal or limited) |
| MUST | Per mug in the collection: estimated value, duplicates count, date added. Overview with total estimated value and counts |
| MUST | Catalog with name, year, series, edition and a rough value range per mug |
| MUST | New mugs reach the app without an app update (catalog manifest and hash, bundled snapshot, background refresh) |
| MUST | All user data and photos stored on the device only. Backup export and import through the share sheet. A picture of the user's own photo can be shared the same way |
| MUST | Guided capture: the user photographs their own mug with an outline overlay, auto shutter, on-device cutout and a normalized canvas |
| MUST | Quick scan (side only): live camera with a mug outline; the app matches the side of the mug against the catalog on the device and shows the three likeliest mugs to tap, with their catalog pictures, saying which are already owned. "More" lists five, with the suggested price when the catalog has one. Nothing is added without a tap (owner, 2026-12-30). Base scanning is dropped (owner, 2026-12-18) |
| MUST | Catalog images as a separate, optional image pack, with a remote kill switch and a fast way to remove one picture (section 4, Fan app safeguards) |
| MUST | Simple, flat, playful design in the app's own style |
| MUST | **Fast, responsive, lightweight** (section 3) |
| MUST | Faster, simpler UX than the existing apps: few taps, no clutter |
| MUST | All catalog images look the same: same frame, same size, same background |
| DONE | Support: GitHub Sponsors only, no in-app tip or purchase (owner, 2026-12-21, section 4) |
| MUST | Settings screen and About screen (unofficial fan app notice, picture notice, contact link, source link, built with AI coding agents) |
| MUST | All text in one place. The UI follows the phone's language list (Norwegian nb/nn/no, Finnish, Swedish, else English) until the user picks one in Settings |
| MUST | Every choice works on Android and on iPhone, so iOS can follow from the same code |
| NICE | Norwegian, Finnish and Swedish UI |
| NICE | Identify any catalog mug from a photo (v2): needs licensed reference images, so it stays out of v1 (section 4) |

## 3. Fast, responsive, lightweight (MUST)

Performance is a feature. Design and animation must never cost speed. Targets, measured on a mid-range Android phone
(for example a 2022 device with 4 GB RAM) in a profile or release build, not in debug:

- Cold start to the first usable frame: under 1.5 s.
- Scrolling the catalog list with 500 mugs: 60 fps, no dropped frames you can see; frame build and raster time under
  16 ms in the Flutter performance overlay.
- Search results update on every key press with no visible lag at 500 mugs.
- Release size: the download size for an arm64 phone under 15 MB, measured with
  `bundletool get-size total --apks=<apks> --device-spec=<arm64 spec>` on the release app bundle. The APK file is
  larger because native libraries are stored uncompressed (the Flutter engine alone is about 11 MB), so the file size
  is not the target. Record the arm64 split APK and the universal APK sizes in each release as information. Decided
  2026-12-07 after the Android spike (`docs/research/android-ocr-spike.md`): arm64 APK 16.7 MB, download about 7 MB.
- Animations only in response to a user action, and built on transform and opacity only. A screen is usable at once:
  a page change takes at most about 350 ms with its pop-up content settled inside it (page turn 300 ms, paper
  slide 240 ms, flipbook flick 320 ms; owner, 2026-12-21); other motions stay under 300 ms (timing table in
  `docs/design/style-guide.md`, section 10). No
  animated layout, no blur, no shadows, no looping animations, no animated gradients.
- Thumbnails are decoded at the size they are shown (`cacheWidth` / `cacheHeight`), never at full source size.
- Catalog JSON is parsed off the UI thread (`compute` or an isolate).
- Few and small dependencies. A new package needs a reason in the pull request.
- Camera, cutout, text recognition, image matching and review code run only when the user opens that feature. Nothing of it runs at start.
- The image pack and every ML model stay out of the APK. A large download (image pack, model) needs the user's go-ahead. The small catalog refresh is automatic.

## 4. Decisions

Made by the owner on 2026-12-03 unless noted.

- **Platforms:** Android and iPhone from one Flutter code base (owner, 2026-12-07). Android is built first and iPhone follows from the same code. Every choice below must work on both. Android-only code (the cutout
  plugin, text recognition) sits behind a small interface so an iOS version can plug in. The `ios/` folder
  exists (iPhone only, iOS 15 and later, placeholder bundle id `dev.example.mukihylly`); what is still missing for a real
  iPhone build is in `docs/plans/ios-gaps.md`.
- **Stack:** Flutter (Dart). Plain Flutter widgets and the SDK where possible.
- **Name:** "Mukihylly" (Finnish for "mug shelf"). Final. No trademarked word in the name.
- **Accounts and sync:** none. No login, no server of our own, no cloud sync.
- **Storage:** all user data and photos on the device only. The collection is one versioned JSON document and the
  photos are files in the app's documents folder. The user can export a backup file and import it again through the
  share sheet. The app also relies on Android Auto Backup (iOS device backup later) and can copy the backup file into a folder the
  user picks (see Backup below). The catalog cache and the image
  pack are left out of the system backup because they can be downloaded again. So are the image vectors and the
  matching model: the vectors are rebuilt from the photos (section 6).
- **Backup (owner decision 2026-12-19): three layers, no account, no data collected.** The app never asks for a Google
  or any other login for backup, and "no data collected" stays true on the Play Data safety form. Evaluation:
  `docs/research/backup-evaluation.md`.
  1. **Android Auto Backup and phone-to-phone transfer** (on by default, no code). Only `user_data.json`, `photos/` and `set_aside/` (collections the app could not read, with their photos, which Settings offers to restore)
     are included (see `backup_rules.xml` and `data_extraction_rules.xml`). Auto Backup silently skips an app whose data
     is over 25 MB, and the app cannot see whether it worked, so no text says "your data is backed up". Settings shows
     the size of the collection and photos and warns above 20 MB. Legacy PNG photos are about ten times larger than
     WebP (about 215 KB against 20 KB), so a phone that still holds many PNGs can pass the limit; the start-up
     migration converts them, and the warning names them. **The `applicationId` must be final before the first
     release**: Auto Backup is keyed to the package name, and a changed id orphans every earlier backup.
  2. **One-tap backup file** (`.mkh`, the share sheet and Import). It holds the collection, every setting, the photos and the scan's own references (`refs.bin`, when there are any).
     The app remembers the date of the last file and the changes since in `backup_state.json`, which no backup rule
     includes, so a restored phone starts at "never" on purpose. A reminder (a sticky note with a Back up now button,
     never a dialog) comes at 10 or more changes, after 30 days with a change, or when the collection first reaches
     10 mugs with no backup; then it waits 14 days. It stays quiet when an automatic copy worked in the last 7 days.
     Reminders can be switched off in Settings.
  3. **Save a copy automatically (optional, Android).** The user picks a folder in the system picker (Google Drive,
     Dropbox, Nextcloud or the phone). The app keeps a persisted permission for that one folder and writes a plain
     backup file when it goes to the background after changes, at most once a day, and keeps the newest 3 of its own.
     **Every name carries a short random tag of the install** (`mukihylly-backup-2026-12-20-k7f3q9.mkh`, kept in
     `backup_state.json`), and only files with that tag are replaced or deleted. Another phone's or an earlier
     install's copies, hand exports and copies written before this rule stay. A lost state file means a new tag.
     An empty collection is never copied. A failed copy is tried again the next day, and after a week of failures the
     backup reminder says so, at most once a week. It never
     sees an account or a token: the phone's own Drive or Dropbox app does the upload. No background worker is
     needed, because data only changes while the app is open. Settings shows the folder and the date of the last
     copy; a lost folder or a failed write is shown calmly with a way to pick again. iPhone: a stub behind
     `FolderCopyPlatform` until the iOS build exists (security-scoped bookmark).
  The page "Keep my mugs safe" says when the last copy was made ("No copy yet.") and has one main button,
  "Save a copy now"; the automatic copy to a folder is the second choice. After the share sheet closes the app says
  only what it knows: "The copy was made. Check that you can find it." or that it was not sent anywhere. Bringing a
  copy back asks first with the numbers on the phone and in the copy, and says it can be undone for 30 days. After it a
  note with no time limit says what came back and offers Undo (while a copy is being saved it says so and stays open);
  the Undo also stays in Settings, "Keep my mugs safe", for at least 30 days, also after the app was closed. Undo swaps:
  the mugs from the copy, with every change made since, are kept at least 30 days in turn, so nothing is wiped and the
  user can switch back. Each kept collection has its own row with day, time and number of mugs; one that the button
  "Undo" replaced has its own title ("Get them back" makes it "Undo" again). Once the promised day is over the row no
  longer names it: it says these are the mugs from before and that they can be deleted, with a button "Delete these"
  under the way to bring them back. That asks first (how many mugs, the wishlist named apart, from which day; the
  photos go too; the mugs in use stay; it cannot be undone), and the coloured button is "Keep these". It refuses, and
  says so, while a copy is saved or mugs are swapped. A phone that had no mug gets no Undo, and the question there promises none.
  Android may close the app while the file picker, the "save as" screen or the folder picker is open. The app starts
  anew and goes on with what was chosen (`FolderCopy.kt`, `LatePick`): a copy to bring back is asked about as usual, a
  copy to save is written before Dart is up. If that fails, no empty file is left and a note offers "Try again".
  Texts (en, nb, fi, sv): plain words (no "export", "import" or "data"): the status lines, the reminder, the three
  steps of "Moving to a new phone" (with "Send my mugs" and "Get my mugs back") and the "no guarantees, no promised uptime" note in About, worded "made by a small
  group of fans". Backup files are not encrypted; say so if someone asks for encryption. Sign-in to Google Drive in the
  app was rejected: it adds an account and Play Services, does not work on iPhone and would likely break "no data
  collected".
- **Camera v1: guided capture only.** The user photographs their own mug. An outline overlay (handle on the right)
  guides the shot. The shutter fires by itself when the mug is centred, the phone is steady and the frame is sharp.
  A manual shutter is always there. The cutout runs on the device (ML Kit Subject Segmentation on Android, iOS later).
  The result is placed on a normalized canvas with a soft shadow baked into the image. Photos never leave the device.
  On Android a photo from the gallery is fetched on a thread of its own, with "Fetching the photo..." on the page
  (`FolderCopy.kt`; a cloud folder can be slow), and the phone decodes it small (`PictureDecoder.kt`): the engine
  would decode a big HEIC at full size.
- **Base scanning is dropped (owner decision 2026-12-18: base scanning dropped; side scan only).** The app never scans or
  reads the base of a mug, so there is no base OCR, no ABC Collection letter picker, no bulk base scan, no flip-card
  capture and no Google Lens handoff for unread bases (issues 30 to 36). The earlier single-base scan decision of
  2026-12-07 and its spike (`docs/research/android-ocr-spike.md`) stay as history only. No text-recognition code or
  ML Kit text model ships in the app.
- **Side scan only.** The user points the camera at the side of a mug (quick scan, below) and the app suggests the
  mug from the catalog. The suggested price is the catalog value hint, shown on the top-5 rows and the scan summary,
  and only when the catalog has one. The scan already says whether the user owns the mug (adding one asks "add another
  copy?"), so a separate "Is this mine?" feature is folded into it (issue 37). The mug is never added without a tap. A
  mug with no catalog match goes to manual search.
- **Quick scan** (owner, 2026-12-17; started in pull requests `feat/scan-matcher` and the scan screen). The user points the camera at
  one mug at a time and the app adds it to the collection with its catalog data (name, year, series, price).
  - **Matches against the catalog.** This replaces "never match the catalog" for this feature. The reference images are
    the image pack's cut-outs, which are local only (the scraped pictures are not licensed), so quick scan works in
    local builds until licensed reference images exist. The code takes its references from a vector file, so
    licensed images later mean new vectors, not new code (section 6, Catalog vectors).
  - **One mug at a time** first. A shelf photo with many mugs is a later, separate project.
  - **A list to pick from** (owner, 2026-12-30). The app shows the likeliest catalog mugs and the user taps one; it
    never adds by itself. Twins are mugs that look too alike to tell apart by picture (the same print in 0.3 L and
    0.4 L, or two colours of one print, or the very same photo): the app is never sure of one, and shows both.
  - **On the phone.** DINOv2-small as a TFLite model (flutter_litert, GPU accelerator off), downloaded or pushed
    after install, never in the APK; the vector file lives next to it. No MobileCLIP (research-only licence).
    Numbers and the gate are in `docs/research/recognition-and-capture.md`, "Spike result 2026-12-17". The spike used
    synthetic and cross-source photos; the owner's real photos still decide before the scan screen merges.
- **Support: GitHub Sponsors only** (owner, 2026-12-18, decided again 2026-12-21). The app has no in-app purchase and
  no tip, and the tip code and the Play Billing plugin are removed. The developer stays a non-trader on Google Play and
  their address and phone number stay private (from 1 March 2027 Google shows them for personal accounts that declare
  trader status, and in-app purchases count as a trader sign). The three scenes that tips were meant to unlock are free
  for everyone. No grant applications for now, and no permission request to Moomin Characters
  before the app goes public (also owner, 2026-12-18).
- **Thank you, sponsors** (owner, 2026-12-20): About has a "Thank you, sponsors" page and the README a section with the
  same names. Only public GitHub sponsors of `kxzl` are named (a private sponsor is never listed or counted). Donations
  unlock nothing and the app collects nothing: the page is plain text from a list kept on the phone, with a link to
  `https://github.com/sponsors/kxzl` that opens in the browser. See the manifest, section 6.
- **Catalog data:** JSON, not Parquet. The maintainer writes it by hand from facts, in own words, and publishes it as
  CC0. Corrections come in through a Forgejo issue template in the catalog repository. The catalog is built by the `muki` tool in
  `tools/catalog/` (plan in `docs/design/photo-to-catalog.md`).
- **Catalog hosting and refresh:** static files in a public, read-only Cloudflare R2 bucket (`mukihylly-catalog-public`;
  Cloudflare Pages is the alternative), under a URL the maintainer controls. `tools/publish/publish.py` uploads, rolls
  back and takes pictures down (`tools/publish/README.md`). A small `manifest.json` carries the version, a SHA-256 per file and the image switch. The app
  ships a bundled snapshot of the catalog, shows the newest valid copy at once and refreshes in the background after
  the first frame. The catalog URL stays configurable.
- **Mug names in the catalog:** the catalog uses the real mug names. This is data that identifies products. The
  Moomin-names rule in `AGENTS.md` is carved out for catalog data only (mug names in catalog entries, ids, image
  file names in the pack, and their display). The app name, icon, store title, interface text and theme names stay
  free of Moomin names. One more place names the rights holders: the About disclaimer (see below).
- **Catalog images:** a full picture catalog as a separate image pack the user can download and remove. It is not in
  the APK. Decision of the owner, 2026-12-19: the published app uses the catalog mug pictures the maintainer has
  gathered (all pictures on disk, including ones taken from shops and collector sites), and accepts the small risk of a
  takedown request. The mug prints are third-party art and the pictures are not licensed, so the safeguards below
  apply. Pictures are processed to one look (cut-out, same canvas, no ribbons or props, issue 22). The app ships no
  picture of its own in the APK, and it never loads a picture from a URL: pictures reach the phone only inside the
  pack, which the user downloads from the maintainer's host (no hotlinking of shop or fan sites). The manifest has a
  remote kill switch flag that hides all catalog images, and one picture can be dropped from the catalog on a complaint.
- **Fan app safeguards** (owner, 2026-12-19). The app is published with catalog pictures, so these five rules hold for
  every release:
  1. **No logos, no Moomin in the identity.** No Moomin logo anywhere. No "Moomin", "Mummi" or similar word in the app
     name, launcher icon, store title, package name or developer name. Character names appear only as plain mug names
     in the catalog. `applicationId` is `no.slob.mukihylly` (permanent once on Google Play; README, Build and test).
  2. **Unofficial fan app notice** on the About screen, in all four app languages (en, nb, fi, sv): "Mukihylly is an
     unofficial fan app for collectors. It is not affiliated with or endorsed by Moomin Characters Oy or
     Arabia/Fiskars. Moomin is a trademark of Moomin Characters Oy. Mug pictures belong to their owners; if you own a
     picture and want it removed, contact us." It is the one interface text that names the rights holders.
  3. **No money.** The app has no tips, no purchases, no ads and no paid features, and no billing code. Support goes
     through GitHub Sponsors (section 4, Support): Settings and About open the sponsors page, and About says there are
     no ads, purchases or paid features.
  4. **Fast removal** of a picture on a complaint, and a "Contact / report a picture" link on About that opens GitHub
     issues (`https://github.com/kxzl/mukihylly/issues`). The steps are in "Removing a picture" below.
  5. **Open source, with a contribution link.** About shows "Source code and contributions" with the address
     `https://github.com/kxzl/mukihylly` (public GitHub mirror). Both links open in the browser and the address is also
     shown as selectable text.
- **Removing a picture** (on a complaint, by the maintainer). A mug shows its no-picture state when its `image` field is
  missing, so removal is a catalog update, with no app update. Steps:
  1. In the catalog source, delete the `image` entry of the mug (or of every mug of the complainant).
  2. Publish a new catalog: raise `version`, set `updated`, write `catalog.vN.json`, put its new SHA-256 in
     `manifest.json`. A phone fetches the new manifest on its daily check after the first frame (at most once per 24 h)
     or at once when the user taps the catalog refresh in Settings. From then on the mug shows the placeholder, even if
     the old pack is still on the phone, because the app looks a picture up by the mug's `image` name.
  3. Rebuild the pack without the file and publish it as `images.vN.pack`: new `images` entry in `manifest.json` (url,
     SHA-256, bytes, a higher `version`). Phones then offer "update available" and the user downloads it (a large
     download needs the user's go-ahead). Until then the old bytes stay unused on the phone. The user can also remove
     the pack in Settings.
  4. In a hurry, set `images_enabled: false` in `manifest.json` first. The next manifest check hides every catalog
     image (the user's own photos stay), and the phone keeps the flag offline. Set it back to `true` after steps 1 to 3.
  5. Delete the old pack and picture from the host (Cloudflare Pages deploy or R2 object), keep pictures out of the
     public repository (no binaries, `AGENTS.md`), and answer the issue.
- **Missing:** a view of all mugs ever made that the user does not own, with filters (in shops now, retired,
  seasonal or limited). The filters are one button, "Show only...", that names what is chosen, and a Wishlist chip
  (with large text the wishlist is behind the button too). Pictures are in full colour. A row does not say "in shops
  now".
- **Find a mug** (owner, 2026-12-21): one search over all mugs, owned or not, by name, other names (`aliases`), series
  and year, ignoring case and accents. Every row says "You have it" (with the count) or "You do not have it", with "I
  have it" and "I want it" and an Undo that stays until the page is left. No slip is pinned for it, so nothing lies on
  the Undo (the round-number stamp still comes). The keyboard's search key brings the first mug found into view with its
  buttons. No match shows close names and ways on. It is
  opened from the shelf and from Missing, which has no search field of its own.
- **The page of a series** (owner, 2026-12-22): every mug of one series on shelves, by year, in a place that never
  changes. A mug the user has stands in full colour with the tick; a missing one is a pale picture in a dashed line, in
  its own place. Whole name and year under each. The top says "You have 6 of 12". A tap on a mug opens its page; on a
  missing one a card with "I have it", "I want it", "More about this mug" and Close, and Undo after a mark. Over 12 mugs
  there is "Show only the missing", with "See the whole series" back in its place. Opened from the series row in
  Overview, "See the whole series" on the mug page and the series line in Find a mug (from 3 letters of its name); Back
  returns to where the user was. It replaces the shelf and the Missing list filtered to a series.
- **Shelf buttons** (owner, 2026-12-21; the camera 2027-01-01, testers did not find it): "Camera" (red) and "Find a
  mug" under the scene, pinned under the title while the shelf scrolls (on a screen under 480 dp high they scroll with
  it). "Camera" does what the camera of the add choice does. The ghost mug stays and opens the add choice. The empty
  shelf has its own buttons instead of these.
- **Ways to Find a mug:** "Find by name" (the add choice of the ghost mug, the empty shelf, the
  camera's download page) and "Find a mug" (shelf, Missing) open the same page, and Back returns to where the
  user was. Its "Add with the camera" also works before the camera's download (not on a phone with no camera
  services); "Find by name" on that download page then goes back to the same Find page.
- **Mug page picture:** in full colour, owned or not; the words on the page say whether the mug is yours.
- **Share my photo** (2027-01-01): on the page of an owned mug with the user's own photo, beside "Retake my photo"
  (under it with large text). Never for a catalog picture: its image rights are not ours. The stored photo is drawn anew
  on a paper-coloured square of 800 x 800 px (a cut-out at 640 px, a plain photo at 720 px) and saved as `my-mug.png` in
  `<cache>/share_picture/`, then handed to the system share sheet (`share_plus`). The phone decodes the photo
  (`PictureDecoder.kt` from Android 9, Flutter before that and on iOS) and plain Dart draws the square, so no picture is
  read back from the graphics chip from Android 9 on. A photo of any size can be shared: the limits of the copy that is
  sent to us do not apply. Only pixels go into the file, and no
  name, text or link goes with it. The next share overwrites the file and the next start deletes it, never right after
  the sheet closes, since the other app may still read it. On Android `share_plus` hands over a copy of its own,
  `<cache>/share_plus/my-mug.png`; it stays, also after "Remove my photo", until `share_plus` shares something again or a
  start finds it more than a day old (only that file is deleted, never the folder). No sheet opens if the user has left
  the page, opened another one, or retaken or removed the photo before the picture is ready. No network and no permission. A closed sheet says nothing; a
  failure says so under the button.
- **Large text** (from 1.3 times, or a screen under 340 dp): the scene is the header band, the shelf holds two mugs to
  a row, and the list ends above the tabs.
- **Collection fields:** per mug, an estimated value (typed by the user, with the maintainer's rough range from the
  catalog as the fallback), a duplicates count and a date added (automatic). The overview shows the total estimated
  value and the counts. Values are rough guides, not valuations.
- **Support:** GitHub Sponsors only, with a "Thank you, sponsors" page (see above). Sponsoring unlocks nothing, and no
  functionality is ever locked. A second set of scenes unlocks for everyone after 14 days of use or 10 owned mugs,
  together with a gentle store-rating prompt (the stores' In-App Review API). No reward is tied to reviewing, because
  store policy forbids it. There are no in-app purchases and no external donation link in the app.
- **Settings:** a contents page. Text size and language are set on it; then one line each, with its state in words:
  Keep my mugs safe, Pictures and camera (downloads and the mug list), Look (scenery, light or dark, lines and letters, motion),
  Order and money (opens with, sort, currency, automatic add), Say thanks and About.
- **Page names:** the tabs are "My mugs", "Missing" and "Overview" and the sign says the page you are on (an empty
  shelf keeps the app name; "My mugs" has the number of mugs under it). Every icon that does something has a word:
  "Settings" on the ribbon, "Back" on the folded corner.
- **About:** an unofficial fan app, not affiliated with or endorsed by Moomin Characters Oy or Arabia/Fiskars, with the
  trademark line, the mug picture line and the contact / report link (see Fan app safeguards), non-profit, free of ads,
  purchases and paid features, built and maintained with AI coding agents, with the source and contribution link and the
  licence page. A "What's new" button opens the notes of each version, newest first, with the user's version marked.
  The notes are bundled (`tools/release/notes/`), so the page works offline; nothing pops up after an update.
  This notice names the rights holders because that is its purpose. It is the one interface text outside the catalog
  that may do so.
- **Send feedback** (owner, 2027-01-01): a line in Settings and a button on About ask "e-mail or GitHub" and open a
  prefilled e-mail to the developer or a prefilled issue (form `something-wrong.yml`) in the user's own app. Filled in:
  app version and build, Android version, phone maker and model, app language and text size, nothing else; a detail the
  phone does not give is left out. Neither of these two is sent by the app
  itself; only the form below is, in a build that has it. All of it is in en, nb, fi and sv. The earlier draft is in `docs/research/support-reviews-disclosure.md`.
- **Write here in the app** (owner, 2027-01-01): in a build with a relay address (`RELAY_URL`) the feedback question
  has a first choice, a form: "Something is wrong" or "I have an idea", a text of at most 3000 characters (counted in
  code points, as the relay does), an optional e-mail address, and a tick, on, "Also send the app version and phone
  model" with the exact lines under it. It says that it goes to the developer, is not public, and that an AI helper may
  read it, with a link to the privacy policy. Nothing is sent without a tap on Send. The text is saved as it is typed
  and stays on the phone until it is sent, deleted (a button, with Undo) or 30 days after the last change. After
  sending, the code is shown and can be copied; the code alone is also kept, and shown when the form is next opened,
  until it has been seen or 30 days have passed. When it cannot be sent, the text stays and the form offers e-mail with
  the text in it. With no answer, the form says so and that trying again is safe, and when the message may have
  arrived it shows its code.
- **Source code:** the app is open source. The code is licensed under GPL-3.0 (owner, 2026-12-19); mug pictures and artwork are not covered.
- **Design style:** the app's own style: coloured-pencil Nordic scenery (default) and an ink-print set, from concept round 3. The interface is a pop-up book: pages turn, content pops up, and things outside the story are
  sticky notes (`docs/design/style-guide.md`, decided 2026-12-07). One scene per app session, or locked to one in settings (issue 12). "Change each time" picks from the scenes of the season (by date: December to February winter, and so on) and the all-year ones; the Advent scene shows only from 1 to 24 December (owner, 2026-12-21). 27 scenes, all free. No licensed Moomin art, no Moomin names.
- **Getting downloads (owner, 2026-12-24):** one tap starts a download, with the size on the button and no second
  question. Only when the phone says that the connection may cost money does the app ask once first; no answer means no
  question. While the mugs are drawings, the app asks once ("Mug pictures too?", 2027-01-01: testers did not find the
  download), when the manifest has told the size; offline, it asks on a later open. It waits for other pages, dialogs
  and slips, is not asked on Overview, and never in a build without catalog pictures, with pictures switched off, while
  the pack is read, installed or downloading, or after "No thanks". "Not now", Back and a tap outside keep the offers:
  on My mugs (under the buttons of the empty shelf, else under the first step), at the top of Missing and of Find a mug.
  "No thanks" on one takes them all away for good. Pictures that arrive fade in on the mugs on screen (300 ms, none with
  reduced motion). Removing is one row, "Make room on the phone", and asks first.
- **Quick scan is live, like a code scanner (owner, 2026-12-18; replaces the one-photo flow of 2026-12-17).** One mug at a time (no shelf mode). All data (name, year, series, value range) stays in the catalog entry; a wishlist mug moves to owned; the way to scan is the ghost mug at the last spot of the shelf: it always opens the same choice of the camera and the name (Find a mug), and the empty shelf shows both as buttons (owner, 2026-12-21). When the scan files are not on the phone, the camera choice first shows one page: why, the size, that it happens once, a button, progress with Cancel, a plain message when offline or out of space, and Find by name. The mug pictures are offered there with their size. Nothing big is downloaded without a tap, and the camera opens by itself when the files are there, with no restart. There is no floating scan button (owner, 2026-12-21: the ghost mug works better). **Fast recognition comes first (owner, 2026-12-19):** the mug is recognised as soon as it is in view, and the mug's picture in the collection is the catalog picture by default. The scan screen
  shows the camera with the mug outline and keeps looking: the next frame's crop and cut-out run while the last one
  is matched (up to two looks under way; about 0.55 s per look on a Galaxy S26 Ultra, a new one every 0.3 s). The
  model loads when the screen opens. There is no hold-still wait: only a frame of a mug being moved (mean change of 12
  or more between two small pictures 120 ms apart), a flat outline or a badly smeared frame starts no look, and such
  a frame does not break a run; only an empty outline does. The camera is at 1x (1080p stream), the same view as the
  photo camera, and the outline takes 90% of the screen width (owner, 2026-12-19); the live crop follows it. No message
  or button lies on the outline: where they would (large text, a screen lying down) it moves up or to the left and gets
  smaller, and a long message scrolls. While the camera opens there is one message.
  **List first (owner, 2026-12-30: "it is much more simple and convenient to just give a suggestion list of 3 mugs
  every time for user to choose").** The live view answers with one thing: a strip of the three likeliest catalog mugs,
  best first, above the controls (near twins both show), each with its year, and "You have it" on an owned one. One tap adds the mug with
  the catalog picture (Undo chip, count, haptic tick) and the loop goes on to the next mug. The strip also has "More"
  (the top 5 of the same look, with year, series and suggested price), "Scan again" and "Search" (the whole catalog by
  name; a pick there adds the mug like a strip tap). The strip is **frozen**: no look runs and nothing in it changes
  until the user taps (owner, 2026-12-19: a finger over the mug made the suggestions change many times a second).
  It comes **at once when the app is sure**: one look whose top mug scores at least 0.78 and is 0.04 ahead of the
  second mug, or the same top mug on two looks in a row, each at least 0.74 and 0.03 ahead, or one look that passes the
  strict auto-add rule. The margin is to the second mug, twins included: the app is never sure of one of two near
  twins. Fitted 2026-12-21 on the real-photo benchmark (DINOv2-224, mug-only catalog, 315 looks, 39 of mugs not in the
  catalog; a twin or a non-catalog mug counts as wrong): one look is sure on 21% of cut-out looks with the first mug
  right in 94% (box: 12%, 95%); with the two-look rule, on 122 pairs of looks of one scene, 30% of scenes with 97%
  right (box: 17%, 95%). On the phone logs of builds 2012 to 2019 it is sure on the first or second look for each of
  the owner's m-17 and m-19 approaches, and never for the m-17 look read as its mini twin. When the app is **unsure**,
  it shows nothing new (no changing guesses) until the same top mug, scoring at least 0.5, led two looks at least 1 s
  apart. **"Add with my own photo"** is a tick at the top of "More": with it on, a tap on a mug cuts the mug again from
  the whole frame at full resolution and keeps the style C bake of it as the mug's photo (baked in the background; the
  live cut-out if the full cut fails). It is off each time the list opens. It never adds by itself (owner, 2026-12-22;
  the setting "Add sure matches automatically" is removed, and a stored `autoAddScans` is ignored). **The phone learns
  the user's mugs (owner, 2026-12-20, `docs/plans/scan-strip-learn.md`):** when the user says which mug a live look
  shows (a tap in the strip, in "More" or in the search), the look's match vector is kept as that mug's own reference
  in `<documents>/personal_refs.bin` (at most 3 a mug, the oldest goes; tied to the model's hash, so a new model drops
  them; Undo removes it; in the `.mkh` backup as `refs.bin`; never uploaded). A look that scores 0.95 or more on an own
  reference is not kept again (a near-copy would push out another angle). When the app was sure of a mug from an own
  reference and the user picks another one, the reference nearest to that look is dropped. A reference lifts only its
  own mug's score and never adds by itself: the auto-add rule judges the catalog scores alone. **It lifts only when it
  is strong (refit of 2026-12-21):** 0.76 or more and 0.075 ahead of every other mug's catalog score for a cut-out,
  0.86 and 0.03 for a box crop. A weaker one changes no score and only puts its mug second in the list. On the
  real-photo benchmark, one photo as the reference and a photo of another, look-alike mug (catalog top 5) as the next
  look, the taught mug came first in 17.6% (cut-out) and 31.2% (box) of looks before, 10.3% and 10.0% now, of which
  9.9% and 9.6% are the catalog's own mistakes. With the live cut-out (MUKI_LIVE_SEG) the app is sure of a look lifted
  by one on one look at 0.82 or more and 0.15 ahead of every other mug (fitted per pair on the real-photo benchmark: no
  twin, other-mug or non-catalog pair passes; build 2019 re-scans scored 0.85 to 0.99, 0.17 to 0.26 ahead); box looks
  need 0.92 and 0.03. A look lifted by one that misses the rule by a little (within 0.06 of the score, at least half
  the lead) holds the unsure strip back for up to 3 looks or 1.5 s, so the run that would be sure is not cut off. The
  catalog score of a lifted look still counts by the catalog's own rules, so a learned mug never needs a better look
  than an unlearned one. Undo of an add from the live loop opens the top 5 of that look, so a wrong add leads straight
  to the right mug (without the "own photo" tick, the camera frame is gone by then; not when the next mug's strip
  is already showing). After a mug was dealt with (a pick in the strip, the list or the search, or a shutter photo; not a
  gallery photo), the same mug is not offered again until the outline has been empty or has shown another mug for
  1.5 s; then picking an owned mug asks "add another copy?". When the app was sure of one mug and the user picked
  another, both count as dealt with; when the phone learned the look, the sure one is let go as soon as the outline has
  been empty or has shown a third mug twice with no look at either between, so it is offered when it comes next (put
  there with no such gap, it waits like the picked one). No frame is looked at until the look is saved. "Scan again", and "None of these" after anything but a gallery photo,
  turn down the mug the app was sure of, so it does not come straight back; the mug dealt with before stays dealt
  with. A reference that was wrong is dropped only
  once the add has happened, and Undo keeps it again. A mug the phone was taught counts as "still the same" only when it is 0.03 or
  more ahead; else the look goes on without it, so the next mug is not hidden (look-alike next mug taken for the last
  one: 17.6% and 31.2% of looks before, 1.1% and 1.0% now, cut-out and box). After Undo, later looks leave that mug
  out until it has been away. Leaving waits up to 20 s for "own photo" bakes, so they are not lost. The loop stops
  while a strip, sheet or question is open and while the app is in the background. The gallery button and a small
  shutter stay as a second way in; a photo answers with the list of likely mugs, with the same "Add with my own photo"
  tick. Debug builds can feed the loop from picture files (`--dart-define=FRAMES=fake`,
  `tools/push_frames.sh`).
  The release build cuts the mug out of the live look with ML Kit before it matches (`--dart-define=MUKI_LIVE_SEG=true`,
  set by `tools/release/build_aab.sh`; top-1 on real photos 2026-12-19: 67/46% clean/degraded). A build without the define
  matches a square box crop around the outline instead (about 300 ms faster, 59/49%). Both wait at the same note
  ("Google Play is fetching a part of the camera", with "Find by name") while Google Play still downloads the cut-out
  module, which it starts when the app is installed. This is not the camera's own download that Settings calls ready.
  **A phone without the cut-out still scans (2026-12-24, for the APK outside Google Play):** the live view, the shutter
  and a gallery photo then use the square box crop (59/49%; a gallery photo uses its middle, which is not measured), with
  the box crop's own bars (own reference 0.92 and 0.03, strip and photo list from 0.6). How much of the square the mug
  fills decides most: on 73 catalog pictures pasted on drawn, cluttered scenes (easier than real photos) the right mug
  came first in 97% at 0.8 of the width, 95% at 0.65, 68% at 0.5 and 25% at 0.35, and every sure answer was right. So
  a small mug in a gallery photo gives a list, often without the right mug. The hint asks to fill the outline, and "Find by name" is always there, as in every state where the camera cannot recognise a mug. No Google Play
  services: at once. A download that hangs, or a phone that only looks as if it had Google Play (microG): after 30 s on
  the page, on later visits 3 s (`no_cutout` in the documents folder, in no backup). The phone is asked again every 3 s
  (15 s when it said no), and the cut-out takes over as soon as it is there (`_goWithoutCutout` in
  `lib/ui/screens/scan_screen.dart`).
  "Add with my own photo" uses the ML Kit cut-out; without one it keeps the square photo as it is, as "My photo" does. The
  sure rule above is the same for box crops and cut-outs (until 2026-12-21 the bar was 0.83 and 0.88 on three
  looks, fitted for at most 2% wrong). The catalog vectors stay segmented cut-outs.
  Every scan photo is written and deleted through `PhotoStore` (WebP on Android, under the lock of the mug): the file
  is written before the entry, the collection is saved (checked) before any other file goes, and Undo deletes the photo
  only after the collection without it is saved. A bake that ends after Undo writes nothing. Undo takes back only what the add did, on the entry as it is now (mark, copies, date): it removes a photo only when the entry still has the exact path and save time this add wrote, and never a photo the mug had before or got from another add; the collection change happens at once, and only the checked save and the deletes run inside the photo migrator's exclusive turn.
- **Data model:** see section 6. Collection data (marks, value, duplicates, date added) is stored separately from the
  catalog, keyed by mug id.

## 5. Open questions

1. **Same look for catalog images:** the maintainer's photos need the same cutout, canvas and shadow as the in-app
   capture (issue 22). The tool that makes the image pack is `muki` in `tools/catalog/`; its image phases are not built yet. Until the
   pack exists, the app frames whatever image it gets (issue 9).
2. **Mug data fields:** beyond the fields in section 6: EAN, designer, market (country-only releases),
   Finnish, Swedish and Norwegian names for search, and `replaced_by` for merged ids. Not decided.
3. **Currency:** a `value_hint` in any currency the app has a fixed rate for (EUR, NOK, SEK) is converted through EUR
   and shown in the display currency chosen in Settings (the detail page, the scan and the Overview total agree).
   A hint in another currency is ignored. The rates are the built-in ones (NOK 11.6, SEK 11.2), or the catalog's optional
   top-level `eur_rates` object (`{"NOK": 11.48, "SEK": 11.05, "updated": "2026-12-20"}`, written by
   `tools/publish/rates.py` from the ECB reference rates) when each rate is positive and within 50 percent of the
   built-in one; a rate that fails that check falls back to the built-in one. A value the user typed keeps its own
   currency; where it is shown in a different currency from the display one, the detail page adds the conversion:
   "€20 (about NOK 232)". Nothing stored changes.
4. **Store listing:** wording only. Keep the maker and Moomin names out of the title, short description, icon and
   keywords, and say it is a fan app. Whether the long description may name Arabia once, factually, is the owner's
   call.
5. **Play Console and tax setup:** no tip products, payments profile or EU trader status are needed (no in-app
   purchase, non-trader).
6. **Release target and timeline:** not decided.
7. **Licence of the code:** GPL-3.0 (decided 2026-12-19).
8. **Image pack size and host:** one file about 6 MB for 200 mugs is expected. Cloudflare Pages allows files up to
   25 MiB. Past that, the pack moves to R2. Measure after the first pack is built.

## 6. Data model

Catalog file (`assets/catalog/sample.json` is the reference for the first four fields):

```json
{
  "schema": 1,
  "version": 1,
  "updated": "2026-12-02",
  "mugs": [
    {
      "id": "vd-1998-lantern",
      "name": "Lantern Valley",
      "year": 1998,
      "retired": 2001,
      "edition": "seasonal",
      "series": "Valley Days",
      "image": "vd-1998-lantern.webp",
      "source_url": "https://example.org/mugs/vd-1998-lantern",
      "value_hint": { "low": 20, "high": 40, "currency": "EUR" }
    }
  ]
}
```

- `id`: stable string, unique, never reused, lowercase letters, digits and hyphens only. Collection data and photo
  file names are keyed by it.
- `name`: required. All other fields are optional; a missing field shows nothing in the UI.
- `year`: the year the mug came out. `retired`: the year it was last sold. No `retired` does not mean it is in shops:
  it may be unknown. The maintainer fills `retired` for every retired mug where the year is known.
- `size_l`: how much the mug holds, in litres, a number over 0. The page of the mug shows it.
- `shop`: what the maker's Norwegian shop said when the catalog was made: `in_stock`, `sold_out` or `coming_soon`.
  A mug is "In shops now" only with `in_stock` and no `retired`. A catalog with no `shop` at all does not offer that
  filter.
- `edition`: `regular` (the default when missing), `seasonal` or `limited`.
- `value_hint`: the maintainer's rough range per mug, rounded, from public asking prices a few times a year. `low` and
  `high` are numbers, `currency` is an ISO code. It is a rough guide, not a valuation. The app never fetches prices
  from a marketplace.
- `image`: a file name inside the image pack. The app never loads an image from a URL: pictures come only inside the downloaded pack. A mug with no `image`, a
  missing file, a failed load, no image pack or the kill switch on shows the placeholder, never an error. The app
  never trusts the size of the source image. The sample file has names only and ships no images.
- `photo_credit`: the name of the person whose own photo the picture is (CC BY 4.0), plain text of at most 60
  characters; `""` when they gave none. The page of the mug says "Photo: name" under the catalog picture, never under
  the user's own photo. The catalog build refuses control characters, direction marks, links and a name with no letter or
  digit. The line is shown
  only when the pack entry that is drawn has `credit` (section 6, Pack file): the catalog updates by itself and the
  pack does not, so the field alone could name someone under an older picture.
- `schema` is the format number. A missing `schema` reads as 1. The app reads 1 and 2. Schema 2 (written by
  `tools/catalog`) only adds optional fields (`introduced`, `series_id`, a top-level `series` list and `replaced`
  map) and keeps `year` filled, so a schema 1 reader works on it. Any other `schema` is an error shown to the user,
  not a crash.
- `version` is the data version. It goes up by one on every publish, so the app never rejects a catalog for its
  `version`; it only compares it with the cached one.
- Unknown fields are ignored.

Manifest (`manifest.json`, next to the catalog on the host):

```json
{
  "schema": 1,
  "version": 42,
  "updated": "2026-12-02",
  "images_enabled": true,
  "files": {
    "catalog": { "url": "catalog.v42.json", "sha256": "..." },
    "images": { "url": "images.v7.pack", "sha256": "...", "bytes": 6300000, "version": 7 },
    "vectors": { "url": "catalog.3f2a9c1b7d40.vec", "sha256": "...", "bytes": 507248 },
    "model": { "url": "model.cebb3690cddc.tflite", "sha256": "...", "bytes": 24839720 },
    "sponsors": { "url": "sponsors.a1b2c3d4e5f6.json", "sha256": "...", "bytes": 310 },
    "scenes": { "url": "scenes.0c1d2e3f4a5b.pack", "sha256": "...", "bytes": 8100000, "version": 1 }
  }
}
```

- `vectors` and `model` are the quick scan files (`<documents>/recognition/catalog.vec` and `model.tflite`). Both or
  neither. An app without them, or an old app, ignores the entries. The app downloads a file only when its SHA-256
  differs from the one it installed (or, for a file put there by hand, its size differs), checks size and SHA-256 and
  that the vectors were made with the model (size and the first 8 bytes of its SHA-256, from the vector header), and
  only then replaces the old files; any failure keeps them. A download that broke off, also by closing the app, goes
  on where it stopped (HTTP `Range`, into a part file named after the SHA-256); the same holds for the image and scene packs. A part is dropped when the user cancels, the phone is full, the manifest names other content or the hash is wrong. The first download and any model update (about 25 MB) wait
  for a tap (the camera's page, or Settings, What the camera needs); a new vector file (about 0.5 MB) is fetched by itself after a catalog
  refresh when both files are already there. The app makes its matcher again when the files change (`MatcherHost`): a match that runs finishes on the old one, the next uses the new files, with no restart. A learned reference of another model is dropped.
- `sponsors` is the list for the "Thank you, sponsors" page (About): `{"schema":1,"updated":"...","sponsors":[{"name":
  "..."}]}`, public GitHub sponsors only, made by `tools/sponsors/fetch_sponsors.py` and published with the catalog
  (`SRC/sponsors.json`). It is optional. The app fetches it after a manifest answer when its SHA-256 differs from the
  stored copy, checks size and SHA-256, keeps it in `<documents>/catalog/sponsors.json` and shows it offline. Any
  failure keeps the stored list and never fails the refresh. Names are plain text: no pictures, no links, no avatar
  requests. A list change alone publishes a new version (the catalog file is fetched again).
- `scenes` is the free scene pack: extra scenery that is not bundled, so the app download stays under the size target
  (section 3). Optional, free, nothing locked behind it. Same pack format as the image pack; its first entry
  `scenes-pack.json` is `{"schema":1,"scenes":[{"id","title","style","diorama","diorama_dark"}]}` (the blocks of
  `assets/scenes/scenes.json`, file paths `<scene id>/<file>`), the other entries are exactly the files those blocks
  name. Built by `tools/scenes/build_pack.py`, published from `SRC/scenes.pack` (a publish without one keeps the live
  pack; a rollback carries it). Settings, Pictures and camera, "Extra scenes": one tap downloads (the size is on the button),
  update when the `version` goes up, remove. The app checks size and SHA-256, refuses a pack whose index does not
  parse or names a file it lacks, unpacks it to `<documents>/scene_pack/v<version>/` and only then switches; any
  failure keeps the old pack. Its scenes join the Scenery list and the random pick and load as files, decoded at the
  same sizes as bundled scenes. At start a missing or damaged pack counts as no pack: its scenes are not listed, a
  chosen one gives way to "Changes each time". The image kill switch does not apply (the scenes are the app's own
  art). An app from before the scene pack ignores the entry.
- The publisher names objects by content (`images.<12 hex>.pack`), so a rollback reuses the old objects. The pack
  `version` only goes up; a catalog `version` inside the file always equals the manifest `version`.

- Only `manifest.json` has a short cache time. The other files have versioned names and a long one.
- The app checks `manifest.json` with `If-None-Match`. On a new `catalog` it downloads the file, checks the SHA-256,
  parses it, and only then replaces its cache. Any failure keeps the old copy.
- `images_enabled: false` is the kill switch. The app then shows no catalog images. A missing flag means `true`.
  The app keeps the last flag it saw, so the switch also holds offline.
- An unknown `schema` is an error shown to the user, not a crash.

Pack file (used by the image pack and by the backup file): one plain file with a 4-byte magic, a 4-byte header
length, a JSON header (`{"entries":[{"name":"...","offset":0,"length":0}]}`), then the bytes of all entries. The
image pack holds one WebP per mug, named by the catalog `image` field, all on the same canvas. An entry may carry
`"cutout": true` (missing means false): the picture is a baked paper cut-out (512 px WebP with alpha, its own paper
margin, pencil edge and flat shadow, made by `tools/photos/cutout.py`), which the app draws bare, with no print card,
in the footprint of a pencil mug. An entry whose picture is a collector's own photo carries `"credit": "<name>"`
(`""` for no name), written by `tools/publish/publish.py` from `photo_credit` of the catalog; only a cut-out may have
one. The app shows that name when the catalog's `photo_credit` is the same, "a collector" when it differs or is gone,
and no line for an entry without `credit`. An older app ignores the key; an older pack has none. With `"foot": [left, right, row]` as well (px of the 512 px picture; since 2026-12-21)
the picture is a close cut: only the china, the handle opening open, no paper and no shadow. `foot` is where the mug
touches the shelf, and the app draws the small hatched shadow there. An app that does not know `foot` draws the picture
the same way without a shadow; a pack without `foot` is drawn as before. `catalog.vec` is never built from close cuts:
the phone compares a scan in the paper look, so the vectors come from the master pack in that look. A photo of the user's own carries the same flag as `photoCutout` in its collection
entry. The camera flow bakes it on the phone (`lib/logic/cutout_bake.dart`, same look as the Python tool, numbers in
`lib/logic/cutout_style.dart`, seeded from the mug id) from the segmenter mask, as a 512 px PNG (stored as WebP, see the storage rule in section 6), in its own isolate,
one bake at a time. When the segmenter fails, times out or its mask is refused, the picture is the print-card photo
and the flag is not set. The backup holds `collection.json` and `photos/<mug id>.webp` (or `.png`). See issue 17.

Catalog vectors (quick scan, `catalog.vec`; written by `tools/recognition`, read by `lib/data/vector_file.dart`). The
catalog photos are turned into vectors once, on a computer, so the phone only embeds the scan. One file next to the
model, `<documents>/recognition/model.tflite` and `<documents>/recognition/catalog.vec`, both left out of backups
and out of the APK. Little endian:

| field | type | meaning |
|---|---|---|
| magic | 4 bytes | `MKVC` |
| version | u16 | 2 |
| model id | u16 length, then UTF-8 | names the model and the preprocessing (`dinov2-small-cls224-hsv03-int8w-v1`) |
| model bytes | u32 | the exact size of the model file that made the vectors |
| model sha256 | 8 bytes | the first 8 bytes of that file's SHA-256 |
| dims | u16 | 576 |
| dtype | u8 | 0 = float32, 1 = float16, 2 = int8 with one float32 scale per row (the app reads all three; the shipped file is 2) |
| count | u32 | number of vectors |
| id count | u32 | number of mugs |
| T | f32 | auto-add score threshold, finite, above 0 and at most 1 |
| M | f32 | auto-add margin, finite, 0 to 1 |
| ids | id count x (u16 length, UTF-8) | catalog mug ids |
| owner | count x u16 | for each vector, the index into ids (a mug has 4 vectors: the cut-out and 3 augmented copies) |
| twin count | u32 | |
| twins | twin count x (u16, u16) | id indexes of two mugs that must never be auto-added |
| padding | zeros | up to the next multiple of 8 from the file start |
| scales | count x f32 | dtype 2 only: scale of each row, `max abs / 127` (a zero row has scale 0) |
| vectors | count x dims x dtype | each row has length 1. dtype 2: signed bytes, value = byte x scale of its row; the app reads them back into floats, so the matcher is the same for all three |

The app checks the file before it trusts it: the dtype is 0, 1 or 2, a scale is finite and not negative, no value is NaN or infinite, the model has the size named in the header (at start-up) and the SHA-256
start (when the model loads), the file is as long as its header says (checked before anything is allocated), T and
M are in range (a NaN or negative T would auto-add every scan), and `dims` is 576. A file that fails is treated as
not installed. The model loads at the first match and is unloaded after 60 seconds with no match.

A vector is 576 floats: the 384-d CLS token of DINOv2-small (L2-normalised) and a 192-bin HSV histogram of the mug
pixels (12 x 4 x 4, square root, L2-normalised, weight 0.3), the whole thing L2-normalised again. The score of a
mug is its best dot product. Preprocessing is fixed (512 px RGBA cut-out over white, area resize to 224, ImageNet
mean and std) and lives in `tools/recognition/recog/preprocess.py` and `lib/logic/mug_features.dart`, which must stay
equal; a parity test compares them. The mug mask for the histogram is derived from the finished cut-out (solid,
not paper coloured, away from the edge). Rule: auto-add when the best score is at least T, leads the second by at
least M, and the best mug is in no twin pair.

Collection (local, one JSON document, `collection.json` in a backup):

```json
{
  "schema": 2,
  "entries": {
    "vd-1998-lantern": { "mark": "owned", "value": 35, "duplicates": 1, "added": "2026-12-03", "ownedSince": "2009" }
  }
}
```

**The mug page and Undo** (usability review, 2026-12-21). The page says the state as a sentence ("You do not have this
mug." / a tick and "You have this mug") and buttons are verbs: "I have this mug" (64 dp), "Put on my wishlist", "Take off
my wishlist". An owned mug has no large button. "How many" shows all copies (`duplicates` + 1) and minus stops at 1.
"Remove from my shelf" is a text button at the bottom; after it, or after "Take off my wishlist", Undo stays in the page
with no time limit until the page is left, and brings back the whole entry. A note with Undo (menu, lists) stays 10 s, a
note without a button 4 s, and while a screen reader is on a note with Undo has no time limit. Moving an owned mug to the
wishlist also offers Undo. There is one such note at a time. A further removal or move joins it ("Undo takes back 2
changes."), the one button takes back all of them, and the 10 s start again; of one mug only the newest change is
kept. A mug put on the shelf or the wishlist with an Undo joins too, but takes the place of the one added before it,
so a series filled in never piles up. A note without a button does not take the note's place: its words are printed
under the note's own (a mark names its mug, "Not saved" comes with the Undo still there, a round number is stamped on
it). An error printed there is not lost with the note: when the Undo is used or a mug page opens, it is shown on a
note of its own, and under the next note once. What works after all takes the errors about it away: a copy, the
automatic copy, mugs brought back, a save (`SlipTopic`). The newest error shows, and "Not saved"; a note is never higher
than half the screen, and what does not fit scrolls. The note is out of sight while a question is open. Bringing mugs
back lays "Getting your mugs..." over the page until they are in place: nothing can be marked or undone meanwhile, and the
page cannot be left. Its Undo ends when its time is out, when a mug page opens,
when a note with another button takes its place, when another collection is swapped in, or when that broke off half way. A "Try again" button
never takes it: that note is printed under it without the button. A mug page
that opens takes away a note with a button, so it never covers the page's buttons; the "removed" note of that same mug
turns into the page's own Undo. A removed mug that is added again while its Undo is on offer, by a tap or by a scan,
comes back with its whole entry (note, own photo, copies), not as a new mug or one more copy; Undo of that add leaves the
entry as it was before the removal. Once the Undo is gone, it is a new mug. A mug's own photo file is never deleted while an Undo for it is on offer
(`CollectionStore.undoHolds`, then `PhotoJanitor`, at least 45 s after the removal); if the app is killed, the removal
counts.

- `mark`: `owned` or `wishlist`. No entry means no mark.
- `value`: what the user thinks the mug is worth, a number, optional. Per copy. Empty means "use the catalog range".
- `duplicates`: how many extra copies beyond the first, a whole number, 0 by default. Only for owned mugs.
- `added`: an ISO date, set by the app when the mug gets its mark (and again when the mark changes). Never typed.
- `ownedSince` (schema 2, owner decision 2026-12-20): when the user got the mug, as the user knows it. Optional text: `yyyy-mm-dd`
  (an exact day, never in the future), `yyyy` (only the year, 1990 or later: the first Arabia Moomin mugs came out in 1990) or `unknown`.
  Missing (or unreadable) means the user never edited it: the app shows `added`. `added` is never changed by an edit. The detail screen
  of an owned mug shows it (a day, "Since 2015", or "Date not known") with a Change date button that opens a small sheet: exact date,
  only the year, I do not know. Settings "Sort mugs by" has an Owned choice: longest owned first (`added` for a mug never edited, a year
  counts as 1 January), unknown last, ties by name. Single mug only, no bulk edit.
- The file `schema` is 2. The app reads 1 and 2 (a schema 1 entry has no `ownedSince`, so it reads as "never edited" and its date stays);
  it writes 2. A higher number is "from a newer version of the app".
- `photoCutout`: `true` when the own photo is a baked paper cut-out (drawn bare, no print card). Belongs to one photo file: a new
  photo or none drops it. Missing means false.
- Entries for an id that is not in the catalog are kept, because the catalog may change. Unknown fields are kept.
  An entry this app cannot read (an unknown `mark`) is kept and written back unchanged; a new mark on that id replaces it.
- A `user_data.json` the app cannot read is never written over: damaged bytes or a schema from a newer app move it to
  `set_aside/user_data.json.bad` (then `.bad.2`, ...); an I/O error leaves it in place and the app saves nothing until the
  next start. Its photos go with it, to `set_aside/photos.bad` (same suffix as the file), so nothing done to `photos/` can
  touch them. Settings shows "Restore set-aside collection" when a readable one exists; restoring swaps it and its photos
  with the current ones. Both moves can be killed at any step and are finished at the next start (the order is in
  `collection_file.dart`); if a move fails, the app saves nothing until the next start. Bringing a copy back is the same
  swap: the replaced collection goes to `set_aside/` with its photos and an `undo.bad.json` mark (same suffix); the scan
  references go with it. A start deletes a marked collection only when, for 37 days in a row, the collection in use held
  at least as many mugs, photos, notes and prices. Those days are counted from start to start, at most 7 each, and the
  count begins again when the clock went back or jumped more than 30 days ahead, so one wrong clock never makes the
  promised 30 days shorter; while anything there is damaged or cannot be read,
  no collection is deleted. "Delete these" deletes one marked collection in the same order: its collection file is first
  renamed to `gone.bad.json` (same suffix), then its photos, scan references and mark go, and that file last. A stop before
  the rename leaves all of it, a stop after it leaves waste that the next start deletes. Photos in `set_aside/` whose
  collection is missing without such a file stay: an older app version may have put that collection back without them. At that moment, in the queue of saves and swaps, the app looks again whether
  the file, its day and its mugs are what the user saw and whether the promised day is over. The phone's clock only
  decides whether the button is there: the question is always asked and names the day the mugs were replaced, never how
  long ago it was. A collection without a mark stays for good, and an older app version sees a marked one as any
  other. Whether a file is there is read from a folder listing, which fails when the disk cannot answer: then nothing is
  moved or deleted, and the next start tries again. While collections swap, no photo is written: a photo being saved is
  finished first and stays with the collection it was made for. The automatic copy keeps, besides the newest 3 days, the last copy made on or before the day a
  collection was set aside, and names a copy of that day `-reset` so it never replaces the copy made earlier that day.
  Only copies with this install's tag count and are removed.
- A save that fails (a full phone) is tried again after 30 s, at the next change and when the app is left. The user is told
  once ("Not saved. The phone may be full."), again on return to the app, and instead of "On the shelf!" while saves fail.
  In a session that can save nothing at all, a mark or a scan says why and adds nothing.
- Total estimated value: the sum over owned mugs of the value per copy times (1 + duplicates). The value per copy is
  the user's `value`, or else the middle of the catalog `value_hint`, or else nothing (the mug adds 0 and is counted
  as "no value"). The screen says "about" and shows how many mugs used the catalog range.
- User photos are files, not fields: `<documents>/photos/<mug id>.webp` (lossy WebP with alpha, quality 80, about 20 KB; on Android, `Bitmap.compress` through `MainActivity`) or `<mug id>.png` (about 215 KB: photos saved before 2026-12-19 until the start-up migration converts them one by one, and phones that cannot encode WebP; iOS for now). The entry's `photo` holds the path of whichever exists. These photos cannot be taken again, so no step may lose one:
  a file is deleted only after the collection that no longer needs it is saved (a checked save, `flushChecked`); all
  work on the files of one mug (save, retake, convert, delete) is serialised by a per-mug lock; the migrator converts
  a photo only while it is still the one it looked at (same path and save time), checks that the WebP is a faithful copy
  (decodes, same width and height, alpha kept) before the PNG goes, and a backup export or import waits for it. At start
  and after an import the app repairs an entry whose file is missing but whose other format exists. A build from before
  this change ignores `.webp` paths (the photo link is dropped when it saves), so installing it over a newer one loses the
  link: the change is one way. A path this build does not know is kept in the entry and written back unchanged. Image pack: `<documents>/image_pack/`. Scene pack: `<documents>/scene_pack/`.
  Catalog cache: `<documents>/catalog/`.

## 7. Work items

Each item is a small issue (see `issues/`, with the order and dependencies in `issues/README.md`). Items that wait
for the maintainer say so.

1. Flutter Android app shell.
2. Mug data model with JSON read and write.
3. Load the catalog from a URL with a local cache.
4. Catalog list screen with name search.
5. Mug detail screen.
6. Owned and wishlist marks on each mug.
7. Save marks on the device.
8. Flat, playful theme.
9. Same-frame image widget.
10. Support: dropped. GitHub Sponsors only, no in-app tip (owner, 2026-12-21).
11. English text in one place.
12. Scenery themes. Waits for the scene images.
13. Catalog manifest, SHA-256 check and background refresh.
14. Not-yet-owned view with filters.
15. Collection fields: estimated value, duplicates, date added.
16. Collection overview: total value and counts.
17. Pack file format.
18. Backup export and import.
19. Guided capture: camera, outline overlay, manual shutter.
20. Guided capture: auto shutter.
21. Guided capture: cutout.
22. Guided capture: normalized canvas with soft shadow.
23. My photo of a mug.
24. Image pack: download, verify, remove.
25. Catalog images from the pack, with the kill switch.
26. Settings screen.
27. Everyone's treat and the store-rating prompt. Waits for issue 12 and a scene to unlock.
28. About screen.
29. Spike: match a new side photo against the owner's own stored side photos by image embeddings (gate for 37). Needs the owner's mugs and phone.
30. Spike: Android ML Kit text recognition on a real phone (gate for 31 to 33). Done 2026-12-07, go. Dropped (owner, 2026-12-18).
31. Text recognition interface: Dart API, Android unbundled ML Kit and iPhone Vision channels. Dropped (owner, 2026-12-18).
32. Single-base scan flow: circle guide, crop, OCR, boilerplate filter, catalog snap, editable confirm, owned check, fallback search. Dropped (owner, 2026-12-18).
33. ABC Collection letter picker. Dropped (owner, 2026-12-18).
34. Bulk scan with a review grid. Later. Dropped (owner, 2026-12-18).
35. Flip-card side-photo capture, reusing issues 19 to 23. Later. Dropped (owner, 2026-12-18).
36. Identify with Google Lens: photo handoff when no name is read. Dropped (owner, 2026-12-18).
37. "Is this mine?": folded into quick scan (the scan says owned and copies); the own-photos matcher is dropped (owner, 2026-12-18).

Not in the app code: the catalog build (`tools/catalog/`, which may move to its own repository), the Forgejo correction
template and the Play Console setup.
