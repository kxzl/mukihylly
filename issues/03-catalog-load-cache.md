# Load the catalog from a URL, with a local cache

Labels: (none)
Add `ready` when: issues #1, #2 are merged

## Goal

Load the catalog from a configurable URL, store the last good copy on the device, and fall back to it with no network.

## Context

Files: `lib/data/catalog_repository.dart`, `lib/data/catalog_cache.dart`, `lib/config.dart` (catalog URL as a constant, overridable with `--dart-define=CATALOG_URL=...`), tests in `test/data/`. Use `package:http` and a small file cache in the app documents directory (`path_provider`) or `shared_preferences`; pick the lighter one and say why in the PR.

Order: (1) show the cached catalog at once if there is one, (2) fetch the URL with a timeout (10 s), (3) if the body parses, replace the cache and publish it, (4) on any failure keep what is shown and expose an error state. With no cache and no network, use the bundled `assets/catalog/sample.json` (the sample stands in for the release snapshot until the maintainer adds the real one under the same path). Keep the fetch step behind a small interface, because issue 13 puts a manifest in front of it and adds the hash check. Parse the JSON off the UI thread with `compute`.

## Acceptance criteria

- [ ] After one good load, a second load with a fake client that throws still returns the cached catalog.
- [ ] A bad body (not JSON, wrong shape, unknown version) or an HTTP error does not replace the cache and gives an error state with a message, not a crash.
- [ ] With no cache and a failing client, the bundled sample catalog is returned.
- [ ] The JSON is parsed with `compute` or `Isolate.run`, not on the UI thread. A test or a code comment shows where.
- [ ] Tests use a fake `http.Client` and a temp directory; no test opens a real socket.
- [ ] Only `http` and one storage package are added. `flutter analyze` and `flutter test` pass.

## Out of scope

Any screen, search, marks, the manifest and the SHA-256 check (issue 13), the daily background refresh (issue 13), image downloading.
