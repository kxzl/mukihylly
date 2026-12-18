# Spike: read the design name from a photo of the mug base

> Note 2026-12-18: base scanning was dropped by the owner (side scan only). This document is history; see `docs/SPEC.md` section 4.

Date: 2026-12-07. Proxy engine: Apple Vision `VNRecognizeTextRequest`, accurate level, English, on-device (macOS). The real target, ML Kit Text Recognition v2 (Latin), was not run. See "What this does not prove".

Update 2026-12-07: the owner decided to ship single-base scan in v1, not v1.1 as the recommendation below says. See `docs/research/ocr-launch-packaging.md` and issues 30 to 35.

Update 2026-12-07 (later): the Android ML Kit spike is done and said go (`docs/research/android-ocr-spike.md`). About 40 % of bases (13 of 32) had no readable name.

## Files

The spike scripts were throwaway and are not in the repo. They were a small Swift program that ran Vision on every variant (language correction on and off), and a Python script with the boilerplate filter, the name extractor, the scoring and a snap-to-catalog check. The test photos are the owner's and stay out of git (`prototype/spike-bottom/` is ignored).

## Photos

Three bases, 4000x3000 with EXIF rotation, so upright 3000x4000. Truth: 174656 "Thingumy & Bob", 174704 "Misabel", 174716 "Friends Forever". The two side shots were ignored.

"Overlay" means a square crop I picked by hand around the base. It stands in for what a circle overlay in the camera UI would give. "centre60" is the central 60 percent of the frame. The base was not centred, but it still fell inside it.

## Raw OCR

- Name line: "Thingumy & Bob", "Misabel" and "Friends Forever" were all found as a separate line. Vision gave confidence 1.0 for most name lines, even when wrong ("Thinguny"). Vision confidence is coarse (1.0, 0.5, 0.3), so it cannot rank candidates.
- Boilerplate was read well: "© MOOMIN CHARACTERS TM", "by ARABIA", the three safe lines. Small glitches: "byARABIA" (no space), "™M".
- The 80th anniversary base gave junk next to the real name: "OMC**", "COMIN", "SO MINE", "COHIHB", "3025", "08 NI". The name line itself was always clean.
- Name text size at full resolution: about 120 to 200 px high. The "DISHWASHER SAFE" lines are about 75 px high.

## Extractor

1. Drop a line if its key (casefold, letters and digits only) is within a 0.8 similarity of a boilerplate string, or contains one of 6 or more characters ("byARABIA"). The boilerplate list: © MOOMIN CHARACTERS TM, by ARABIA, ARABIA, FINLAND, MOOMIN, MOOMIN80, DISHWASHER/MICROWAVE SAFE, OVEN TO TABLE.
2. Drop lines with fewer than 3 letters.
3. Keep mixed-case lines as the name. Script names are mixed case, and all-caps leftovers are almost always noise (OMC**, COMIN). All-caps leftovers are kept only as a low-trust fallback when no mixed-case line exists. That fallback never fired on these photos.
4. Optional: snap the candidate to the closest name in the catalog (similarity of 0.8 or more). The catalog in the test is a toy list of 17 names, so this part is optimistic.

## Results (3 photos per row, language correction on; "off" gave the same or slightly worse)

Exact = identical string. Normalized = casefold, "&" equals "and", punctuation and spaces ignored. Snap = snap to catalog gives the right name.

| Variant | Exact | Normalized | Snap to catalog |
|---|---|---|---|
| full (3000x4000) | 3/3 | 3/3 | 3/3 |
| centre crop 60% | 3/3 | 3/3 | 3/3 |
| overlay crop (about 2000 px) | 3/3 | 3/3 | 3/3 |
| full downscaled to 1024 long side | 2/3 | 3/3 | 3/3 |
| overlay downscaled to 1024 | 2/3 | 2/3 | 3/3 |
| overlay 800 / 512 / 384 / 256 px | 2, 3, 2, 2 /3 | 2, 3, 2, 2 /3 | 3/3 each |
| full rotated 90 / 180 / 270 | 3/3 each | 3/3 each | 3/3 each |
| full 1024 rotated 90 / 180 | 3/3 each | 3/3 each | 3/3 each |
| overlay rotated 90 / 180 | 3/3 each | 3/3 each | 3/3 each |
| overlay tilted 20, 135, -30 degrees | 3/3 each | 3/3 each | 3/3 each |
| overlay tilted 45 degrees | 2/3 | 2/3 | 3/3 |

Every miss is the same line: "Thingumy & Bob" read as "Thinguny & Bob" (m read as n) or with a lost space ("&Bob"). "Misabel" and "Friends Forever" were exact in all variants, in both settings. The boilerplate filter let no junk through: across the 60 rows per setting (20 variants times 3 photos) there was no empty or junk candidate.

Raw OCR without the filter failed in other ways: 174716 at 256 px lost "1945" and the 80 logo text, 174704 at 256 px lost two of the three "safe" lines, and at 45 degrees it garbled the last one. None of that touched the name line.

## Failure modes

1. Script letter confusion. m/n, rn, missing space around "&". It appears when the name is under about 20 px per letter. It is the only real error found.
2. Resolution. Under about 400 px across the base (name line 16 px or less per line) the script font starts to slip. Vision still read names at 256 px, but ML Kit's guidance (from memory, not checked offline) is about 16x16 px per character at minimum, so expect failure sooner.
3. Rotation. Vision is rotation-tolerant, so these tests say little about ML Kit. ML Kit Latin is tuned for roughly upright text. Plan on upright capture plus a manual retry.
4. Logos and junk on the anniversary base ("OMC**", "COMIN", "80"). The mixed-case rule removed them.
5. Not tested: glare on glossy glaze, blur, fingers over the text, worn or dishwasher-faded prints, older bases. The three photos have no strong glare. Old-style bases (crown stamp, per the earlier research) have a different layout and may have no design name at all.

## What the capture UI should do

- Show a circle overlay: "fit the base in the circle". Crop to the overlay square on the phone before OCR. This also fixes the off-centre base and gives the text enough pixels.
- Keep full-resolution input to ML Kit. Do not downscale below about 1500 px across the base. Downscaling is the only thing that made names worse here.
- Ask for upright: put the text readable, the Moomin figure at the top. Add a "rotate" tap and a "retry" tap. If nothing useful is found in the first pass, try the crop rotated 90 degrees (and 180) once in the background before showing a failure.
- Never save the OCR result on its own. Show the candidate in the name field, editable, with a few catalog matches below it. The user confirms.
- Snap to the catalog with an edit distance of 2 or less. That turns "Thinguny & Bob" into "Thingumy & Bob" and costs almost nothing. If nothing is within 2, show the raw text and the search box.
- Treat the OCR confidence as useless for ranking (Vision gave 1.0 to wrong text). Use the catalog distance instead.

## Shared names (Misabel, Friends Forever and so on)

The base gives the printed name and sometimes a year logo. It does not give the design. If the catalog has several entries with the same printed name:

1. Show a short pick list of those entries, each with its catalog thumbnail, year and series. The user taps one. The side photo the user takes anyway is shown as a reference next to the list.
2. Order the list: if the base shows a year mark (for example 1945/2025 for the 80th), rank entries from that year first. The text lines "2025", "1945" and "MOOMIN80" are already in the OCR output. Year parsing is cheap.
3. If there is only one match, prefill and show "Is this it?" with the thumbnail and a "no, choose another" action.
4. Matching the side photo against the user's own photos (issues 29 and 37) cannot rank this pick list, because the mug is not yet in the collection. Catalog matching by image is v2. Neither is needed for v1.1.

## What this does not prove

- ML Kit on Android may behave differently. Vision is often stronger on script fonts and handles rotation. Expect more misreads of the m/n kind and worse results for upside-down or sideways text. The snap-to-catalog step is what covers this.
- Three photos from one phone, one evening, one owner. Two of the three share a layout, and the third is a newer anniversary base. Nothing about older mugs.
- The catalog snap was tested against a made-up 17-name list. A real catalog with 200 mugs has more near-collisions (for example "Moomin Love" and "Moomin Lover"), so keep a pick list rather than auto-accept.
- The hand-picked overlay crop is the best case. A real user will place the base less well.

## Recommendation

Build "scan base, prefill name, user confirms" in v1.1, as an optional shortcut, not as a replacement for typing or search. Reasons: cost is small (ML Kit Latin text recognition comes in a bundled and a Play-services-delivered form. I did not check sizes offline. Check them against the 15 MB APK budget in `docs/SPEC.md`), no photo leaves the device, and on these three bases the name line was found every time. It only fills a text field, so a wrong read costs one tap.

Before building, run a second spike with ML Kit on a real Android phone with 15 to 20 bases, including older mugs, glossy glare, and a bad angle. Pass bar: the right name, after catalog snap, in the top 3 for at least 80 percent of current-design bases. If older bases fail, say so in the UI ("works for current mugs").

Also update `docs/research/recognition-and-capture.md` and `docs/SPEC.md` line 86: "bottom-stamp scanning is rejected" is true for crown stamps and era, but not for current bases that print the design name.
Multi-base test (Apple Vision, composites of 3 sample bases): 3x1 @1333px/base 3/3; 3x3 @1000px 9/9; 2x3 with bottom row upside down @1333px 5/6; same @666px 6/6.

## Real multi-base photo (one photo, 14 bases, 4000x3000, Apple Vision)
- Whole photo: read Mymble's mother (as "Mymblé's mother"), Hemulen, The Hobgoblin, Friends Forever, Little My ("Litle My"),
  Moomintroll, Thingumy & Bob ("Thenguny & Bob"): 7 of 9 printed names, all snap to catalog.
- Per-base crop rescued Snorkmaiden (8/9). Moomin Valley (curved display font) not read even cropped.
- ABC Collection (2 mugs): "ABC COLLECTION" read; the letter is a drawn glyph, not text: user picks A-Z or image match.
- 3 bases have no design name (only "by ARABIA"; one with "2019"; one "MOOMIN ARABIA FINLAND").
- Net: OCR names about 8 of 14 mugs in a real collection. Needs base detection + crop + quick manual fallback.
