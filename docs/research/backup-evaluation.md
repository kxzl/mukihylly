# Backup: how the app keeps user data (2026-12-19)

Short record of the evaluation behind the SPEC decision "Backup: three layers, no account". The longer write-up with
the options table, the draft texts and the Play Data safety reading was made for the owner on 2026-12-19.

## Decision

No sign-in to Google Drive (or anything else) inside the app. Three layers, none needs an account:

1. Android Auto Backup and phone-to-phone transfer: already on. Prove it, show the size, warn above 20 MB.
2. One-tap backup file (`.mkh`): exists. Remember the last file, remind gently.
3. Optional "Save a copy automatically" into a folder the user picks in the system picker.

## Why not Drive sign-in

- It adds an account to an app whose promise is "no account".
- It needs Play Services libraries (against the performance rules and de-Googled phones), an OAuth client, a consent
  screen and a privacy policy page.
- It does not work on iPhone.
- The app itself would send data to Google, so "no data collected" on the Play Data safety form would likely be false.
  A folder the user picks leaves the upload to the phone's own Drive or Dropbox app.

## Facts to keep in mind

- Auto Backup skips an app whose data is over 25 MB without an error, and the app cannot see whether a backup
  happened. No text may say "your data is backed up".
- Auto Backup is keyed to the package name. The `applicationId` must be final before the first release.
- WebP photos are about 20 KB, legacy PNG about 215 KB. With WebP the limit is about 1,100 photos; with PNG about 115.
- The backup file is not encrypted. Anyone with the file can read it.
- "No data collected" means: we collect no data about you or your collection. Downloading the catalog and picture
  pack is an ordinary web request that carries nothing about the collection.

## Effort and order

Auto Backup proof and size meter (1 day), backup file polish and reminder (1 to 1.5 days), folder copy on Android
(2 to 3 days), iOS later (2 to 2.5 days). Drive appData sign-in was estimated at 5 to 8 days plus upkeep and skipped.
