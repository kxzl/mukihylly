# Spike: match a new side photo against the owner's own side photos

Labels: needs-owner
Add `ready` when: issues #19 to #23 are merged (the photos must come from the guided capture) and the owner has about 50 mugs to hand (30 owned, 20 not owned) and a real Android phone.

Status 2026-12-18: a first spike ran for quick scan (catalog matching, `docs/SPEC.md` section 4) on synthetic and cross-source photos: go, DINOv2-small, numbers in `docs/research/recognition-and-capture.md`, "Spike result 2026-12-17". This issue stays open for the owner's own photos: they still decide the auto-add rule (opt-in, off by default). "Is this mine?" (issue 37) and base scanning are dropped (owner, 2026-12-18). Re-run with `tools/recognition` (`--queries`).

## Goal

Find out in one day whether a new photo of a mug side can be matched against the user's own stored side photos well enough to say "you already own this" without wrong answers. The output is numbers and a go or stop decision, not app code. A go starts issue 37.

## Context

Read `docs/research/recognition-and-capture.md`, section 2 (models, hard cases) and `docs/SPEC.md`, section 4 ("Is this mine?"). Decided by the owner on 2026-12-07: matching runs only against the user's own side photos (issue 23), on the phone, with an image embedding per photo and nearest-neighbour search over the owned mugs (hundreds at most). Candidates: DINOv2-small and MobileNetV3. Do not use MobileCLIP (its licence is research-only). The model is downloaded after install, never bundled in the APK. Photos and vectors never leave the device.

Matching the whole catalog by photo is not part of this spike. It stays v2, because it needs licensed reference images: the shop's terms forbid downloading its images, which is why catalog matching was parked. The reference images here are the owner's own photos.

A false "you already own this" is worse than a miss. So the spike must pick a similarity threshold. Below it the app says "no match in your collection".

Experiment: take 30 owned mugs. Store one side photo of each made with the guided capture (the "stored" set). Take a second, new photo of each on another day or in other light (the "query" set). Take photos of 20 mugs the owner does not own with the same capture (friends, shops, a meetup). Include as many same-print pairs as possible in a different colour or size (0.3 L against 0.4 L), because these are the hard case. Build vectors for both models with the same cutout and canvas. Measure on a computer: top-1 right rate of the query set against the stored set, false "owned" count for the not-owned set at several thresholds. Then measure model size (fp32, fp16, int8) and time per match on the phone. The throwaway code lives outside the app (a script or a scratch branch) and is not merged.

## Acceptance criteria

- [ ] A short report in `docs/research/` with, for both models, top-1 on the owned mugs, false "owned" count on the not-owned mugs at each threshold tried, the model sizes (fp32, fp16, int8), the download size, the time per match on the phone, and the hard cases (same print in two colours, 0.3 L against 0.4 L, glare).
- [ ] A clear line: go or stop. Go means top-1 right on at least 90 % of the owned mugs and at most 1 false "owned" among the 20 not-owned mugs, both at one chosen threshold, and the model download and time per match are small enough for the owner (suggested: under about 25 MB and under 1 s per match). For go, name the model, the threshold and the vector layout.
- [ ] If go, follow-up changes to issue 37 are proposed in the report. None are filed by this issue.

## Out of scope

Matching the catalog by photo (v2, needs licensed images), building the feature (issue 37), base text scanning (issues 30 to 36), bundling a model in the APK, any change to the app.
