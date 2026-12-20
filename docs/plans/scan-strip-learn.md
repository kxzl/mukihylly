# Quick scan: strip first, then learn the user's own mugs

The owner chose "strip + learn" on 2026-12-20. Build waits for the owner's go after #157 merges.

## Goal

On real phone looks, catalog pictures score about 0.70 to 0.79. The card needs 0.88 to stay under 2% wrong cards, so it
almost never shows. Instead:

- The strip is the main path. One tap on a suggestion adds the mug. This already works today (with Undo).
- Each confirmed look teaches the phone that mug. The next scan of the same mug can then reach the card.

## What is saved

- A **personal reference**: the look's match vector (576 floats: 384 model, 192 colour). Saved when the user confirms a
  mug, whether by a strip tap, the card's Yes, or a pick from the top 5. Not saved on an automatic add, and not on Undo
  (Undo removes it).
- **At most 3 per mug.** A new one replaces the oldest.
- **One file**, `<documents>/personal_refs.bin`. Not in `recognition/`, which "Remove quick scan data" deletes. A small header holds the model hash, so a new model drops
  the old references, which no longer fit it. The body holds a mug id and a vector per reference, about 2.3 KB each.
  500 mugs × 3 is about 3.5 MB.
- **Backup:** the `.mkh` pack gets an entry `refs.bin`. Older app versions skip entries they don't know, so old apps can
  still read new backups. A restore brings the references back if the model hash matches.
- Never uploaded. The Settings "your data stays on your phone" text covers it; one more line names it.

## How matching uses them

- The matcher isolate gets the references with the catalog vectors. A reference only ever raises its own mug's score.
  The personal score is the best dot product with that mug's references, kept apart from the catalog score.
- A **personal look** counts toward the card when all of these hold:
  - the personal score is at least **0.92**;
  - it leads by at least 0.03 over every other mug's best score, catalog or personal;
  - the same mug comes out on top on 3 looks in a row.
- Otherwise the catalog rule from #157 applies unchanged.
- **Twins** (from build-report.json): a personal look of a mug in a twin pair can show the card, never an automatic add.
  It must also beat the twin's own personal score, if the user has one, by 0.03.

### Benchmark behind the 0.92 bar

The benchmark has 300 real photos. A query photo was scored against another photo used as the "personal reference":

| Pairs | Pass at 0.88 | Pass at 0.92 |
|---|---|---|
| Same mug (266 pairs) | 48% cut-out, 63% box | 17% cut-out, 36% box |
| Twin pairs (66) | 6 | 0 |
| Other mugs (86,960) | 0 cut-out, 6 box | 0 |

These pairs are different photos from different places. A re-scan on the same phone in the same room should score higher
than this, so the pass rate is a floor. The phone test checks it.

## Steps

1. `PersonalRefs` store: read and write the file, at most 3 per mug, model-hash check. Unit tests.
2. Save on confirm, drop on Undo (scan screen and `ScanAdder`). Widget tests.
3. Matcher: send the references to the isolate, score them, return the personal score per candidate. `MugIndex` tests.
4. Decider: the personal rule and the twin rule. Tests, including the two below.
5. Backup: the `refs.bin` entry, written and restored. Restoring from an older backup without it still works. Tests.
6. `docs/SPEC.md` scan section and the Settings privacy line (`_t`, nb, sv, fi).
7. Full test suite and analyze, phone build, then the owner scans each of the two mugs 3 times.

## Tests that guard the 2% cap

- A twin look: the user has a reference for m-19, and the camera sees m-116 at a personal score of 0.91 for m-19. No card.
- A twin look above the bar: the m-19 reference scores 0.93, but m-116's catalog score is 0.91. The lead is under 0.03, so
  the strip shows both.
- A reference never raises another mug: a reference for A cannot add to B's score.
- After a model update the old references are dropped and nothing asks from them.

## What done means

- On the phone, the second or third scan of a mug confirmed once shows the card in under 1 s.
- The m-19 / m-116 pair never shows a wrong card.
- `.mkh` backup and restore keep the references.
- Full suite and analyze pass. The PR is open; the coordinator merges.

## Prod changes

None. Everything stays on the phone. No catalog, R2 or server change.

## Open risk

The same-room effect could let a twin pass, for example two mugs with the same print scanned on the same table. The 0.03
lead and the "card only, never auto" rule for twins limit that. The phone test with m-19 and m-116 is the check.
