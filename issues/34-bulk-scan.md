# Bulk scan: many bases in one photo, with a review grid

Status: dropped (owner, 2026-12-18): base scanning is out; side scan only.

Labels: blocked, later
Add `ready` when: never until the owner asks. It needs issue #32 shipped and real use of it.

## Goal

Let the user photograph several mug bases at once (for example 4 to 9 on a table), read each name, and review all the results in one grid before anything is added.

## Context

Read `docs/research/base-scan-ocr-spike.md` (multi-base composites and the real 14-base photo) and `docs/research/ocr-launch-packaging.md` (section 4 and "What the real-photo test changes"). Decided on 2026-12-07: bulk scan is v1.1 or later.

Facts from the spike: whole-photo OCR alone loses names (7 of 9 printed names), and a per-base crop gave 8 of 9. About 4 of 14 bases print no design name. The risk is base detection, which no spike has tested. Start with a spike inside this issue: detect circular bases by clustering OCR line boxes or by a circle search, crop each, rotate each crop (0, 90, 180, 270) and keep the best catalog match.

Plan: base detection and per-base crop, per-base rotate retry, a review grid with accept, fix or skip per base (each cell shows the crop, the matched name and a search box for the fix), the ABC letter picker from issue 33 per cell, and a fast manual fallback for bases with no name (partial text prefilled, the photo shown for reference). Nothing is added to the collection until the user confirms the grid.

## Acceptance criteria

- [ ] A report or a section in the PR gives the detection and read rates on at least three real multi-base photos and says whether the feature is worth shipping.
- [ ] If go: the review grid, the per-base fixes and the confirm step are built with fake recognizer tests; no base is added without a confirm.
- [ ] No new heavy package. `flutter analyze` and `flutter test` pass.

## Out of scope

The side photos (issue 35), image recognition of designs (issues 29 and 37), cloud processing of photos.
