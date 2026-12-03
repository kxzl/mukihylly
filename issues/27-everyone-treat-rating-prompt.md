# Everyone's treat and the store-rating prompt

Labels: blocked
Add `ready` when: issues #7, #12, #26 are merged, and the maintainer has added a scene marked `"unlock": "treat"` to `assets/scenes/scenes.json`

## Goal

Unlock a second cosmetic for every user after 14 days of use or 10 owned mugs, and ask once, gently, for a store rating through the stores' own prompt.

## Context

Read `docs/SPEC.md` (section 4, Support) and `docs/research/support-reviews-disclosure.md`, section 2. Store policy forbids any reward for ratings or reviews, and the app cannot tell whether a user rated. So the unlock is for everyone and says nothing about reviews. The rating prompt is separate and never linked to the unlock in any text or code path that depends on its result.

Files: `lib/data/treat_store.dart`, `lib/logic/treat_rule.dart`, `lib/data/review_gateway.dart`, small UI changes, tests. Use the `in_app_review` package (flutter.dev, works on both stores; one new dependency with a reason in the PR) behind a `ReviewGateway` interface so tests use a fake.

- **Rule:** the treat unlocks when 14 days have passed since the first run, or 10 mugs are marked owned (wishlist does not count). Store the first-run date once, with the other local data, from an injectable clock. Store `treat_unlocked` and `review_asked` flags.
- **Unlock:** the scene with `"unlock": "treat"` becomes a choice in the Scenery row (issue 12). Show one short message once when it unlocks ("A new scene is ready: <title>. Find it in Settings."). Before it unlocks, the Scenery row shows the rule and progress ("Add 10 mugs or wait 14 days to unlock a scene: 4 of 10 mugs, 9 days left"). The text says nothing about ratings.
- **Rating prompt:** on the next app start after the unlock message has been shown, once per install, after the first frame, call the gateway's request-review. Do not ask a question first, do not add a button that triggers it, do not show it on the support screen, and do not show it again. The store may show nothing; that is fine.
- Support users keep their own tip scene (issue 10); the two unlocks are independent.

## Acceptance criteria

- [ ] With a fake clock and collection: 13 days and 9 owned mugs do not unlock; 14 days alone unlocks; 10 owned mugs alone unlock; 10 wishlist mugs do not.
- [ ] The treat scene is offered only after the unlock; before it, the Scenery row shows the progress text.
- [ ] The review request is called once, on the start after the unlock message, never before, never twice (fake gateway), and never from the support screen.
- [ ] No string in `Strings` that mentions rating, review or stars is shown together with the unlock message or progress text (test over the strings used by those widgets).
- [ ] Nothing here runs before the first frame. `in_app_review` is the only new package. `flutter analyze` and `flutter test` pass.

## Out of scope

Drawing the treat scene, a "Rate the app" row, tracking whether the user rated, the tip products (issue 10), iPhone testing.
