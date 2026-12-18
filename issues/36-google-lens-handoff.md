# Identify with Google Lens: hand the photo to Lens when the base gives no name

Status: dropped (owner, 2026-12-18): base scanning is out; side scan only.

Labels: (none)
Add `ready` when: issue #32 is merged.

## Goal

When a scan finds no usable name, offer one button that opens the photo in Google Lens, so the user can identify the mug there and come back to search with the name. We send nothing ourselves and store nothing.

## Context

Read `docs/SPEC.md` (section 4, Single-base scan) and `docs/research/android-ocr-spike.md`. Decided by the owner on 2026-12-07: about 40 % of bases have no readable name (curved script, no name, ABC glyphs), and the owner chose a Google Lens handoff over our own matching of the catalog by image. That needs reference images of every design, and the shop's terms do not allow downloading its images. (Later the same day the owner added matching against the user's own side photos, issue 37. It uses no shop images. Its "no match" screen reuses this button, so build it as a small shared widget.) Lens also works for collections other than Moomin. That is an idea, not part of this issue.

Lens has no API that returns results to an app. The flow is one way: we hand the photo over, the user reads or copies the name in Lens (Lens can copy text), comes back, and pastes or types it into our search. No autofill from Lens.

Android: share the photo through a `FileProvider` content URI with `ACTION_SEND` (`image/jpeg`) targeted at the Google Lens or Google app. Check the current package names and whether a direct Lens intent exists before coding, and cite the source in the PR. If neither app is installed, hide the button. iPhone: the Google app accepts shared images through the share sheet. If a direct handoff is not possible, use the system share sheet with a hint to pick Google. Only if an `ios/` folder exists by then; otherwise a short note in the PR.

Privacy: the photo leaves the phone only when the user taps the button, and the button label says so ("Identify with Google Lens: sends the photo to Google"). Delete the temporary file when the user returns, the same as the scan photo.

When the user comes back to the app, the result screen of issue 32 is still open with the name field focused, so a paste goes straight into search.

## Acceptance criteria

- [ ] The button shows on the result screen only when no catalog match was found, and only when a target app is installed (a test with a fake installed-app check covers both cases).
- [ ] The label says that the photo goes to Google. Nothing is sent before the tap (a test checks that no share intent is built before it).
- [ ] The temporary photo is deleted when the user returns, and also on the next app start if the app was killed in between.
- [ ] After return, the name field on the result screen has focus.
- [ ] The PR lists the package names and intent used, with the source, and says on which phone it was tested.
- [ ] `flutter analyze`, `flutter test` and `flutter build apk --release` pass.

## Out of scope

Our own image matching of the catalog (v2), matching against the user's own photos (issues 29 and 37), any web or cloud API call from our app, reading results back from Lens, other collections than Moomin.
