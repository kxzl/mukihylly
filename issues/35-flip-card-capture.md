# Flip-card side-photo capture

Status: dropped (owner, 2026-12-18): base scanning is out; side scan only.

Labels: blocked, later
Add `ready` when: never until the owner asks. It needs issues #19 to #23 and #32 merged.

## Goal

After a base is scanned and confirmed, ask for the side photo of the same mug in one flow, so the user's own photo is saved without a second trip to the detail screen.

## Context

Read `docs/SPEC.md` (section 4, Camera v1 and Single-base scan) and issue 23 (My photo). Decided on 2026-12-07: this is v1.1 or later. It reuses the guided capture (issues 19 and 20), the cutout (issue 21), the normalized canvas (issue 22) and the photo store (issue 23). No new capture code.

Flow: on the result of issue 32, the user confirms the mug, then a "flip" step opens the guided capture for the side print. The result goes through the same cutout, canvas, Keep or Retake and as-it-is choices as issue 23 and is saved as `<documents>/photos/<mug id>.png`. The user can skip the side photo at any step. When bulk scan (issue 34) exists, the flow runs per base in the review grid, one side photo after another.

## Acceptance criteria

- [ ] With fake scan, capture, segmenter and a temp directory: confirming a mug then taking the side photo writes `photos/<id>.png`; skipping writes nothing and still marks the mug.
- [ ] The photo code is the code from issue 23, not a copy (a test or a review note shows one `PhotoStore`).
- [ ] All text from the strings file. No network and no real camera in tests. `flutter analyze` and `flutter test` pass.

## Out of scope

Changes to the cutout or the canvas, several photos per mug, a gallery picker, recognition of the side print (issues 29 and 37).
