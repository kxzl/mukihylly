# First issues for Mukihylly

Thirty-seven issues, one small Markdown file each, one pull request each. File them in the new Forgejo repo `mukihylly/mukihylly` after the seed is
pushed and the automation is running.

## Format

Each file is one issue:

- First line `# Title`: the issue title.
- `Labels:` the labels to set when you create it. `Add ready when:` says when to add the `ready` label.
- The body is the part from `## Goal` to the end. It has the four sections the automated planner and reviewer
  expect, in this order: `## Goal`, `## Context`, `## Acceptance criteria`, `## Out of scope`.

Workers only claim an issue that has the `ready` label, no assignee, and an author on the allowed list (the project
maintainer and the project's reviewer user). So the issues must be created by the maintainer's account, or by the project's reviewer
user, not by a random account.

## Labels

The workflow labels are created when the repo is set up: `ready`, `in-progress`, `needs-review`, `changes-requested`,
`blocked`, `hard`, `big`, `small`, `claude-only`, `priority`, `idea`, `tooling`, `needs-owner`, `retry`. Issues 34 and 35 also use `later`, which is not in the standard set: create it by hand.

- `small`: also open to the free models (cheap, weak). Issues 2, 5, 11 and 17 carry it.
- No size label: normal work, goes to the paid DeepSeek models.
- `hard`, `big`, `claude-only`: only a Claude lane takes them. The project has one OpenCode lane and no Claude lane, so
  do not use these labels until a Claude lane is added.

## Order

Only issue 1 starts as `ready`. Keep at most three `ready` at a time (the project limit on open pull requests is 3).
Suggested waves, each after the previous one is merged:

1. Issue 1 (shell). Or skip it if the seed already holds the generated shell: see `ONBOARDING.md`.
2. Issues 2, 8, 11 (model, theme, strings). Issue 17 (pack file format) can go in any wave after 1.
3. Issues 3, 9, 26 (catalog loading, image frame, settings screen).
4. Issues 4, 5, 13 (list, detail, manifest and refresh).
5. Issue 6, then issue 7 (marks, then saving them).
6. Issues 14, 15, 19 (not-yet-owned view, collection fields, capture screen).
7. Issues 16, 18, 20, 21, 22 (overview, backup, auto shutter, cutout, normalized canvas).
8. Issues 23, 24 (my photo, image pack download), then 25 (catalog images and kill switch).
9. Issues 12, 10, 27 (scenery themes, tips, everyone's treat) as the maintainer adds the scene images. They start as `blocked`.
10. Issue 28 (About screen) any time after 26. Do it before the first store release.
11. Issue 30 (Android OCR spike, `needs-owner`) as soon as the owner has a phone and the bases. It needs only a phone. If it says go, issues 31, 32, 33 follow in that order (31 needs 1 and 11; 32 needs 3, 4, 5, 7, 8, 11, 15, 19 and 31). They are in v1, so finish them before the first store release. If it says stop, ask the owner what to cut.
12. Issue 29 (own-collection photo-match spike, `needs-owner`) after 23 is merged, when the owner has about 50 mugs and a phone. It is in v1. If it says go, issue 37 ("Is this mine?", needs 11, 15, 19 to 23, 36) follows: finish it before the first store release. If it says stop, ask the owner what to cut. Matching the whole catalog by photo is v2 (licensed images) and has no issue.
13. Issues 34 and 35 (bulk scan, flip-card capture) stay `blocked` and `later` until the owner asks.

Each file's `Add ready when:` line is the hard dependency. The waves also keep parallel pull requests from touching
the same files.

## Dependencies

| Issue | Title | Needs |
|---|---|---|
| 1 | App shell | none |
| 2 | Mug data model | 1 |
| 3 | Load the catalog, cache | 1, 2 |
| 4 | Catalog list and search | 1, 2, 3, 8, 11 |
| 5 | Mug detail | 1, 2, 4, 8, 11 |
| 6 | Owned and wishlist marks | 1, 2, 4, 5, 8, 11 |
| 7 | Save marks | 6 |
| 8 | Flat theme | 1 |
| 9 | Same-frame image widget | 1, 8 |
| 10 | Support: tips that unlock a cosmetic (file `10-donation-link.md`) | 1, 8, 11, 12, 26, and a scene with `"unlock": "tip"` |
| 11 | Strings file | 1 |
| 12 | Scenery themes | 26, and the scene images |
| 13 | Catalog manifest, hash, background refresh | 3, 26 |
| 14 | Not-yet-owned view with filters | 2, 4, 6, 8, 11 |
| 15 | Collection fields | 2, 5, 7, 11 |
| 16 | Collection overview | 4, 15 |
| 17 | Pack file format | 1 |
| 18 | Backup export and import | 7, 15, 17, 26 |
| 19 | Capture: camera, overlay, manual shutter | 1, 8, 11 |
| 20 | Capture: auto shutter | 19 |
| 21 | Capture: cutout | 1 |
| 22 | Capture: normalized canvas | 1 |
| 23 | My photo of a mug | 5, 7, 19, 21, 22 |
| 24 | Image pack download | 13, 17, 26 |
| 25 | Catalog images and kill switch | 4, 5, 9, 13, 24 |
| 26 | Settings screen | 1, 8, 11 |
| 27 | Everyone's treat and rating prompt | 7, 12, 26, and a scene with `"unlock": "treat"` |
| 28 | About screen | 8, 11, 26 |
| 29 | Spike: match a new side photo against the owner's own side photos | 19 to 23 merged (needs the owner's mugs and phone) |
| 30 | Spike: Android ML Kit text recognition on a real phone | none (needs a phone and bases) |
| 31 | Text recognition interface (Dart, Android ML Kit unbundled, iPhone Vision) | 1, 11, 30 says go |
| 32 | Single-base scan flow (with the owned check) | 3, 4, 5, 7, 8, 11, 15, 19, 31 |
| 33 | ABC Collection letter picker | 32 |
| 34 | Bulk scan with a review grid | blocked, later (needs 32) |
| 35 | Flip-card side-photo capture | blocked, later (needs 19 to 23 and 32) |
| 36 | Identify with Google Lens (photo handoff when no name is read) | 32 |
| 37 | "Is this mine?": match a camera photo against my own side photos | 11, 15, 19 to 23, 36, and 29 says go |

Settings rows are added by the feature issues: 12 (Scenery), 13 (Refresh), 18 (Backup), 24 (Pictures), 10 (Thanks),
28 (About). Issue 26 builds the screen and the registry first.

## How to file them

By hand: open `$FORGEJO_URL/mukihylly/mukihylly/issues/new`, paste the title and the body, set the labels.

With the API (the Forgejo base URL in `FORGEJO_URL`, the maintainer's token in `FORGEJO_TOKEN`, never in a file in this repo). One issue:

    f=issues/02-mug-model.md
    title=$(sed -n '1s/^# //p' "$f")
    body=$(sed -n '/^## Goal/,$p' "$f")
    jq -n --arg t "$title" --arg b "$body" '{title:$t, body:$b}' |
      curl -sS -X POST -H "Authorization: token $FORGEJO_TOKEN" -H 'Content-Type: application/json' \
        -d @- $FORGEJO_URL/api/v1/repos/mukihylly/mukihylly/issues

Labels by API need label ids (`GET /repos/mukihylly/mukihylly/labels`), so for labels it is easier to set them in the
web UI, or to ask the PM tooling (its `create` tool takes labels by name).
