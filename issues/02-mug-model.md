# Mug data model with JSON read and write

Labels: small
Add `ready` when: issue #1 is merged

## Goal

Add an immutable `Mug` model and a `Catalog` model that read and write JSON as described in `docs/SPEC.md`, section 6.

## Context

Files: `lib/models/mug.dart`, `lib/models/catalog.dart`, tests in `test/models/`. A mug has `id`, `name`, `year`, `retired`, `edition`, `series`, `image`, `sourceUrl` (JSON key `source_url`) and `valueHint` (JSON key `value_hint`, a small `ValueHint` class with `low`, `high` and `currency`). `id` and `name` are required; the rest are optional (`null`). `edition` is an enum `regular`, `seasonal`, `limited`; a missing or unknown value reads as `regular`. Add the getters `inShops` (no `retired`) and `isSeasonalOrLimited`. See section 6 of the spec. A catalog has `schema` (int, a missing value reads as 1), `version` (int, the data version), `updated` (string, optional) and `mugs`. Use `assets/catalog/sample.json` as the reference input. No code generation packages: write `fromJson` and `toJson` by hand.

Parsing rules: unknown fields are ignored; a mug with no `id` or no `name` is skipped, not fatal, and a catalog with a missing or non-list `mugs` throws a clear `FormatException`; a `schema` the app does not know (anything but 1 or 2; schema 2 only adds optional fields this issue ignores) throws `UnsupportedCatalogSchema`. Any `version` number is accepted: it counts publishes, not formats.

## Acceptance criteria

- [ ] `Mug.fromJson` and `toJson` round-trip every field, and `null` fields are left out of `toJson`.
- [ ] Unit tests cover: a full mug (with `retired`, `edition` and `value_hint`), a mug with only `id` and `name`, unknown extra fields, an unknown `edition`, a bad `value_hint` (ignored, not fatal), a bad mug skipped, a bad catalog, an unknown schema, a missing schema (reads as 1), schema 2, a high `version` such as 42 (accepted). Tests use inline JSON for the new fields; `assets/catalog/sample.json` is not changed by this issue.
- [ ] The test that loads `assets/catalog/sample.json` from disk (`File`, not the network) parses all 12 mugs.
- [ ] `Mug` has value equality (`==`, `hashCode`) and is `const`-constructible.
- [ ] No dependency is added. `flutter analyze` and `flutter test` pass.

## Out of scope

Loading from a URL, caching, any UI, marks (owned or wishlist).
