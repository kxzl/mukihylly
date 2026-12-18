# "Is this mine?": match a camera photo against my own side photos

Status: dropped (owner, 2026-12-18): folded into quick scan, which already says whether a scanned mug is owned and how many copies. Base scanning is out; side scan only. The text below is history.

Labels: blocked, needs-owner
Add `ready` when: issue #29 says go, and issues #11, #15, #19, #20, #21, #22, #23 and #36 are merged.

Status 2026-12-18: quick scan added an on-device matcher (`lib/logic/mug_matcher.dart`, TFLite through flutter_litert, DINOv2-small, `lib/logic/mug_features.dart` for the preprocessing) that this issue can reuse with the user's own photos as the references. Still blocked as above; the interface and the model file format are already there.

## Goal

Let the user point the camera at a mug (the side print, or a base with no readable name) and learn whether it matches a mug they already own, using only their own side photos on the phone.

## Context

Read `docs/SPEC.md` (section 4, "Is this mine?"; section 6, image vectors), the report from issue 29 (model, threshold, vector layout) and issues 19 to 23 and 36. Decided by the owner on 2026-12-07. The reference images are the user's own side photos from issue 23, never shop or catalog images. Matching the whole catalog by photo is v2 and not part of this issue.

Files: an interface `lib/logic/image_embedder.dart` (`Future<List<double>> embed(File photo)`, throws `EmbedderUnavailable`), an implementation behind it, `lib/data/vector_store.dart`, `lib/logic/own_match.dart`, `lib/data/model_download.dart`, `lib/ui/screens/is_this_mine_screen.dart`, tests. Use the model and runtime named in the issue 29 report. The model is downloaded after install, with the user's go-ahead, never in the APK. A runtime package needs a reason and an APK size note in the PR.

Flow:

1. An "Is this mine?" entry on the catalog screen. If the model is not on the phone, show its size and ask for the go-ahead first. A refusal or a failed download leaves the feature off with a plain message. The rest of the app is not affected. The download can be removed in Settings (issue 26).
2. Open the guided capture (issues 19 to 22) with the cutout and the normalized canvas. The photo goes through the same canvas as the stored photos. If the cutout is unavailable or refused, use the photo as it is, as in issue 23.
3. Embed the photo and search the vectors of the owned mugs by cosine similarity. Take the best match. If its similarity is at or above the threshold from issue 29, show that mug with its photo, name and copies ("You have this, 2 copies"), and open its detail screen on tap. Otherwise show "No match in your collection", the search field and the Google Lens button from issue 36.
4. Vectors: one per side photo, stored in `<documents>/vectors/<model id>.bin` keyed by mug id, never in `collection.json` or the catalog. Compute the vector when a photo is saved (issue 23) and when a photo is removed, delete its vector. When the model version changes, or the file is missing or unreadable, rebuild all vectors from the photos in the background. The vectors need no backup of their own and are left out of the backup file (issue 18) and the system backup.
5. The camera photo is deleted after the match and is not saved. Nothing leaves the phone.

Performance: the model loads only when this screen opens and is released after use. Embedding and search run off the UI thread.

## Acceptance criteria

- [ ] With a fake embedder and fake vectors: a photo above the threshold shows the right owned mug and its copies; one below shows "No match in your collection", search and the Lens button; an empty collection goes straight to "No match".
- [ ] A test checks the threshold: two owned mugs with near vectors (same print, two colours) never return a match below it. A miss is allowed, a wrong match is not.
- [ ] Saving a photo writes its vector, removing a photo deletes it, and a changed model version or a missing vector file rebuilds all vectors from the photos (fake embedder, temp directory). The vectors are not in `collection.json`, the backup file or the catalog (test).
- [ ] The model download asks first, shows its size, and a refusal or failure leaves the feature off without a crash. The model is not in the APK (the PR states the APK size change). `EmbedderUnavailable` shows a plain message and search.
- [ ] The camera, model and embedder are created only when the screen opens, and released on close. The camera photo is deleted after the match. No network except the model download, and none in tests. All text comes from the strings file.
- [ ] `flutter analyze`, `flutter test` and `flutter build apk --debug` pass.

## Out of scope

Matching the catalog by photo (v2, needs licensed images), several photos per mug, a gallery picker, cloud upload of photos or vectors, changes to the cutout or canvas, bulk matching, reading a name from the base (issues 30 to 33).
