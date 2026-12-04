# Catalog manifest, SHA-256 check and background refresh

Labels: (none)
Add `ready` when: issues #3 and #26 are merged

## Goal

Put a small manifest in front of the catalog download. The app checks the manifest, downloads a new catalog only when its version changed, verifies the SHA-256, and refreshes in the background once a day.

## Context

Read `docs/SPEC.md`, section 6 (Manifest) and `docs/research/catalog-data-and-hosting.md`, section 4. Builds on issue 3: its repository, cache and parse step stay. The configured URL (`CATALOG_URL` in `lib/config.dart`) now points at `manifest.json`; the catalog and image pack URLs in it are relative to the manifest URL.

Files: `lib/models/manifest.dart` (fields `schema`, `version`, `updated`, `imagesEnabled`, and the `files` entries for `catalog` and `images` with `url`, `sha256`, and for images also `bytes` and `version`), changes to `lib/data/catalog_repository.dart` and `lib/data/catalog_cache.dart`, `lib/data/catalog_refresh.dart`, tests. Use the first-party `crypto` package for SHA-256 (one new dependency).

Order: start as in issue 3 (newest valid of cache and bundled sample, shown at once). After the first frame, at most once a day (store the time of the last check), fetch `manifest.json` with `If-None-Match` and a 10 s timeout. On 304 stop. On a new `catalog` version download the catalog file, check its SHA-256 against the manifest, parse it (off the UI thread), and only then replace the cache. Keep the last manifest in the cache too, with its `images_enabled` flag (a missing flag is `true`), and expose the flag to the rest of the app (issue 25 uses it). Any failure keeps the old cache and sets an error state with a message. No background service: the refresh runs on app start only.

Add a "Refresh catalog" row to the settings screen (issue 26). It ignores the once-a-day limit, runs the same steps and shows "Up to date", "Updated to <date>" or the error.

## Acceptance criteria

- [ ] A fake client that serves a manifest and a catalog with the right hash updates the cache and publishes the new catalog.
- [ ] A catalog whose hash does not match, a cut-off body, a bad manifest, an unknown manifest `schema`, an unknown catalog `schema` or an HTTP error all keep the old cache and give an error state, never a crash.
- [ ] A 304 on the manifest downloads nothing. The second check inside 24 hours makes no request (fake clock).
- [ ] `images_enabled: false` is read, stored with the cache and still reported after a restart with no network. A missing flag reads as `true`.
- [ ] The refresh starts after the first frame and does not block the cached catalog from showing. The settings row shows the three results.
- [ ] Tests use a fake `http.Client` and a temp directory; no test opens a socket. `crypto` is the only new package. `flutter analyze` and `flutter test` pass.

## Out of scope

Downloading the image pack (issue 24), using the kill switch (issue 25), signing the manifest, WorkManager or any background service, choosing the host.
