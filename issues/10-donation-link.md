# Support: tip products that unlock one cosmetic

Labels: blocked
Add `ready` when: issues #1, #8, #11, #12 and #26 are merged, and the maintainer has added a scene marked `"unlock": "tip"` to `assets/scenes/scenes.json`

(The file is still called `10-donation-link.md`. The issue was a donation link. The owner replaced it on 2026-12-03 with in-app tips.)

## Goal

Let a user say thanks with a small one-time purchase. Every tip unlocks the same one cosmetic, the supporter scene. Nothing else changes: no function of the app is ever locked.

## Context

Read `docs/SPEC.md` (section 4, Support) and `docs/research/support-reviews-disclosure.md` (section 1). Store policy: a reward for a payment must go through the store's billing, so there is no external donation link in v1 and no `DONATION_URL`.

Files: `lib/data/support_store.dart`, `lib/data/purchase_gateway.dart`, `lib/ui/screens/support_screen.dart`, tests. Use the Flutter `in_app_purchase` package (one new dependency, give the one-line reason in the PR). Wrap it in a small `PurchaseGateway` interface (load products, buy, restore, a stream of purchase updates) so tests use a fake and so StoreKit can plug in on iPhone later.

Products: 2 or 3 tiers, product ids as constants (placeholders: `tip_small`, `tip_medium`, `tip_large`), all **non-consumable**. The maintainer creates them in Play Console, sets the prices (the research suggests NOK 15, 39, 99) and tests on a test track; this issue does not. Buy with `buyNonConsumable`, listen on `purchaseStream`, call `completePurchase` for every delivered purchase, and call `restorePurchases()` on first start of the support screen and from a "Restore" button. A purchase marks one local flag `supporter` (stored with the other local data). Trust the store's result: no server and no receipt check.

The cosmetic: the scene in `scenes.json` with `"unlock": "tip"` (see issue 12). It is hidden in the scenery choices until `supporter` is true. The support screen shows what the tip unlocks, the tiers with the store's own price strings, and a short thank-you line once unlocked. Words: "tip", "thanks". No mention of reviews, and no charity or fundraiser wording. If the store or the products are not available (no Play services, no network, products not found), the screen says so in one line and the rest of the app is unaffected. Reach the screen from a row in the settings screen (issue 26).

Performance: load products only when the support screen opens. Listen to `purchaseStream` from the moment the app starts only if the package needs it for pending purchases; do it after the first frame.

## Acceptance criteria

- [ ] With a fake gateway, buying any tier sets `supporter`, calls `completePurchase`, and the tip scene appears in the scenery choices. Without a purchase it does not.
- [ ] `restorePurchases` with a fake restored purchase sets `supporter` on a fresh store (reinstall case).
- [ ] A cancelled or failed purchase changes nothing and shows a short message, not a crash.
- [ ] Products not found or store unavailable: one line of text, no crash, no button that does nothing.
- [ ] The only thing `supporter` changes is the tip scene being offered. A test or a code comment shows no other feature reads the flag.
- [ ] Tier names and prices come from the store's product details; all other text comes from the strings file. No test or code opens a real store connection.
- [ ] Only `in_app_purchase` is added. Nothing in the support code runs before the first frame. `flutter analyze`, `flutter test` and `flutter build apk --debug` pass.

## Out of scope

Creating the products in Play Console, the payments profile and tax set-up, an external donation link or service, StoreKit and iPhone testing, the everyone-treat and the rating prompt (issue 27), server-side receipt checks.
