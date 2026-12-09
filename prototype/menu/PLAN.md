# Menu prototype: plan

The scaffold is done: every screen exists, settings for look and collection work, the rest are stubs. We fill it in
one step at a time, each step is one small commit on `proto/menu-prototype`. Open design questions are in
`README.md` ("Not decided"); each step below names the ones it settles.

## Step 1: settle the collection look (questions 1, 5, 6, 7)

- Shelf: decide card size (3 per board now), name under the mug or on tap only, duplicates badge.
- Quick "I own it" from Not yet owned (swipe, long press or a second icon next to the heart).
- Filters: one chip row or two groups (availability + edition).
- Check the app bar buttons on every scene, pencil and ink.

## Step 2: settings content (question 11)

- Agree the final row list and order. Current groups: Look (Scenery, Theme, Motion), Collection (Opens with, Sort,
  Currency), Language, Catalog, Backup, Pictures, Thanks, About.
- Decide which extras stay for v1: Currency, Default view and sort, Language, Theme and Motion. Each one that stays
  becomes a new issue or an addition to issue 26.
- Inline segmented control for 2 to 3 options, sub-screen for longer lists.

## Step 3: overview and values (questions 3, 4, 10)

- Currency rule for typed values.
- Meaning of "N of M from the rough guide".
- Nudge to type a value for mugs with no value.

## Step 4: motion and dark mode (question 9)

- Scene pop-up rise from issue 12 (layers, 520 ms, overshoot), with the reduced-motion fade.
- Dark mode with the scene art: dim, or darker scenes only.

## Step 5: stubs that need a look (question 8)

- Mug detail with an image frame (issue 9) and "my photo" entry point (issue 23).
- Pictures, Backup and Thanks flows as click-through screens.
- About text from `docs/research/support-reviews-disclosure.md`.

## Step 6: hand over to the app

- Update issues 14, 16 and 26 (and add issues for the kept extras) with the decisions.
- File the issues on Forgejo in the waves from `issues/README.md`.
