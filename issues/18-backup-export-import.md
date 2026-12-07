# Backup export and import

Labels: (none)
Add `ready` when: issues #7, #15, #17, #26 are merged

## Goal

Let the user export a backup file of their collection and photos through the share sheet, and import it again. Also switch on Android Auto Backup for the same data.

## Context

Read `docs/SPEC.md`, sections 4 (Storage) and 6. All data stays on the device: the backup is a file the user moves themselves (to Drive, to a mail, to another phone). No account, no server.

Files: `lib/data/backup_service.dart`, rows in the settings screen (issue 26), the Android backup config, tests.

- **Export:** write one pack file (issue 17) named `mukihylly-backup-<date>.mkh` into the temp folder with the entry `collection.json` (the stored collection document, unchanged) and every file in `<documents>/photos/` as `photos/<name>`. Then open the share sheet for that file with `share_plus`. Nothing is uploaded by the app.
- **Import:** pick a file with `file_selector` (flutter.dev), read it with `PackReader`, check that `collection.json` parses and has a known `version`, then show a confirm dialog "This replaces your collection and photos on this phone" with the counts from the file. On confirm, replace the collection and the photos folder. On any problem, change nothing and show a message. Photos in the file that are not `photos/<id>.png` are skipped.
- **Auto Backup:** in the Android manifest set `android:allowBackup="true"` with `android:dataExtractionRules` and `android:fullBackupContent` that include the collection storage and `<documents>/photos/` and exclude `<documents>/catalog/`, `<documents>/image_pack/`, `<documents>/vectors/` and `<documents>/models/` (the last two come with issue 37 and can be rebuilt or downloaded again). iOS device backup needs no code.
- Two dependencies, `share_plus` and `file_selector`, each with a one-line reason in the PR.

Performance: building and reading the pack runs off the UI thread. The settings rows do no work until tapped.

## Acceptance criteria

- [ ] Export then import on a fresh store (temp directory, in-memory storage) restores the same entries, unknown fields and photo files.
- [ ] A file that is not a pack, a pack with no `collection.json`, a bad `collection.json` or an unknown `version` changes nothing and shows a message from the strings file.
- [ ] The confirm dialog shows before anything is replaced; cancelling changes nothing (widget test).
- [ ] Export shares a file through a fake share function; no test opens the real share sheet or picker.
- [ ] The manifest and backup rules include and exclude exactly the paths above (a test or the PR text shows how you checked).
- [ ] The two rows (export and import) are in the settings screen. All text comes from the strings file. `flutter analyze`, `flutter test` and `flutter build apk --debug` pass.

## Out of scope

Cloud sync, merging two collections, automatic scheduled backups, encrypting the file, backing up the catalog cache, the image pack, image vectors or the downloaded model, iPhone testing.
