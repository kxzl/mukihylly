# Catalog auto-update, M0 and M1: host, pull path, publisher

Owner said "go" on 2026-12-19 for M0 and M1 of the catalog auto plan (`reports/catalog-auto-plan.html` in the handover).

## Goal

A phone fetches the catalog, the picture pack, the quick scan vectors and the model from a public URL by itself, and the
maintainer can publish, roll back and take a picture down with one command each.

## Steps

M0, host and pull path
1. Public read-only R2 bucket `mukihylly-catalog-public` (r2.dev address now, custom domain later). Prod change.
2. Manifest gets `files.vectors` and `files.model`; old apps ignore them (`lib/models/manifest.dart`).
3. `RecognitionRepository` downloads them: SHA-256 and size from the manifest, vectors checked against the model, temp
   files, rename into place, old files kept on any failure. A Settings row "Quick scan data" starts the first download
   and model updates (about 25 MB, user confirms); a new vector file follows the catalog by itself.
4. `CATALOG_URL` stays a build-time define (`--dart-define=CATALOG_URL=https://<host>/manifest.json`), a public address.

M1, publisher (`tools/publish/publish.py`, README next to it)
5. `publish` (with `--dry-run`): checks the local folder (hashes agree, no rebake mid-way), bumps the version, uploads
   content-named objects, reads each back, writes `releases/vN.json` and `denylist.json`, then `manifest.json` last,
   reads it back (restores the old one on failure), keeps the last 10 releases.
6. `rollback [--to N]`: republishes old bytes as version live+1 (catalog `version` rewritten, pack and vectors reused).
7. `takedown MUG`: drops the picture from catalog and pack, records the denylist, publishes, deletes old packs that hold it.
8. `images on|off`: kill switch without a version change. `status`.

## Done means

- `flutter analyze`, `flutter test`, `tools/publish` pytest green.
- Staged publish into a folder host reproduces what the app reads; rollback and takedown tested on it.
- Prod: bucket exists, current catalog, pack, vectors and model are uploaded, anonymous GET of manifest and one image works,
  the bucket cannot be listed anonymously.

## Prod changes this plan includes

Create the public bucket; upload the current `local-catalog/` (about 30 MB: catalog 92 KB, pack 4.8 MB, vectors 0.5 MB,
model 24.8 MB). The owner accepted publishing the pictures on 2026-12-19.

## Owner steps (needed once; the existing `~/.config/r2` token only reaches the `dr-share` bucket and cannot create buckets)

1. Open https://dash.cloudflare.com/?to=/:account/r2/new and create the bucket `mukihylly-catalog-public`
   (location: automatic).
2. Open the bucket, Settings, "Public Development URL", Enable (type `allow`). Copy the `https://pub-....r2.dev` address.
   Later: "Custom Domains", Connect, for a domain you own (a custom domain also gets the CDN cache).
3. Open https://dash.cloudflare.com/?to=/:account/r2/api-tokens, "Create API token", permission "Object Read & Write",
   specify bucket `mukihylly-catalog-public` only. Do not paste the values in chat. In a terminal, one hidden prompt per value:

       mkdir -p ~/.config/mukihylly-r2 && chmod 700 ~/.config/mukihylly-r2
       for n in account_id access_key_id secret_access_key; do osascript -e "text returned of (display dialog \"$n\" default answer \"\" with hidden answer)" > ~/.config/mukihylly-r2/$n; done
       chmod 600 ~/.config/mukihylly-r2/*

   (`account_id` is on the R2 overview page; the other two are shown once when the token is created.)
4. Tell the agent "bucket ready" with the `pub-....r2.dev` address (a public address, fine in chat). The agent then runs
   `publish --dry-run`, `publish`, and checks anonymous access.

## Not in this plan (M2 and later)

Detector, scraper, automatic builds, digest, watchdog, retired tracking. `takedown` also leaves the vector file as it is.
