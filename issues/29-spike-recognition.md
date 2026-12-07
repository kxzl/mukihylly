# Spike: recognize a mug from a photo by image embeddings (v2)

Labels: blocked, later
Add `ready` when: never until the owner asks. It needs the guided capture (issues 19 to 23), the catalog images and a real catalog.

## Goal

Find out in one day whether the side print of a mug can be matched to the catalog well enough to build "identify by photo". The output is numbers and a go or stop decision, not app code.

## Context

Read `docs/research/recognition-and-capture.md`, sections 2 and 4 (and "Later"). Decided on 2026-12-03: recognition is v2, it uses image embeddings and nearest-neighbour search over precomputed vectors (DINOv2-small or MobileNetV3, model and vectors downloaded after install, never in the APK), Reading the design name from the base with text recognition is a different feature and is in v1 (issues 30 to 33). This spike is only about matching the side print by image, for mugs whose base prints no name. The old verdict that bottom-stamp scanning is rejected was corrected on 2026-12-07. Do not use MobileCLIP (its licence is research-only).

Experiment: take 30 real mugs and 2 photos each (front and back of the print, handle to the right), made with the guided capture. Build vectors for the catalog photos of the same mugs with DINOv2-small and with MobileNetV3, using the same cutout and canvas on both sides. Measure top-1 and top-5 match rate on a computer, then the model size and the time per match on a mid-range Android phone. The throwaway code lives outside the app (a script or a scratch branch) and is not merged.

## Acceptance criteria

- [ ] A short report in `docs/research/` with top-1 and top-5 for both models, the model sizes (fp32, fp16, int8), the time per match on a phone, and the hard cases (same print in two colours, 0.3 L against 0.4 L, glare).
- [ ] A clear line: go (top-5 at or above about 90 %) or stop, and for go, which model, the vector file layout and the size of the download.
- [ ] If go, follow-up issues are proposed in the report (model download, vector file in the manifest, two-shot capture, top-5 result screen). None are filed by this issue.

## Out of scope

Building the feature, base text scanning (issues 30 to 35), bundling a model in the APK, any change to the app.
