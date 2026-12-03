# Pack file format: read and write

Labels: small
Add `ready` when: issue #1 is merged

## Goal

Add a tiny reader and writer for the plain "pack" file the image pack and the backup file both use.

## Context

Read `docs/SPEC.md`, section 6 (Pack file). No UI, no network, no new package: only `dart:io` and `dart:convert`. Files: `lib/data/pack_file.dart`, tests in `test/data/`.

Format: a 4-byte magic (`MKHP`), a 4-byte big-endian header length, a UTF-8 JSON header `{"entries":[{"name":"...","offset":0,"length":0}]}`, then the entry bytes one after another. `offset` counts from the start of the data section. Entry names are plain relative names with `/` allowed (for example `photos/vd-1998-lantern.png`); names with `..`, a leading `/` or a backslash are refused.

API: `PackWriter` (add entries from bytes or files, write to a file in one pass) and `PackReader` (open a file, list the names, read one entry by name as bytes or as a stream, without loading the whole file into memory). Reading and writing run off the UI thread when the caller needs it; the classes themselves do plain async file I/O.

## Acceptance criteria

- [ ] A written pack reads back with the same names and bytes, including an empty entry and a name with `/`.
- [ ] A bad magic, a cut-off file, a header length larger than the file, an offset or length outside the file, and a refused name each give a clear `FormatException`, never a crash or a read outside the entry.
- [ ] Reading one entry from a 20 MB test pack does not load the other entries (check with a counting wrapper or a code comment that shows where).
- [ ] Tests use a temp directory. No dependency is added. `flutter analyze` and `flutter test` pass.

## Out of scope

Compression, encryption, signing, hash checks (callers do those), the backup and image pack features themselves (issues 18 and 24).
