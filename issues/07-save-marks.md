# Save marks on the device

Labels: (none)
Add `ready` when: issue #6 is merged

## Goal

Persist the marks so they survive an app restart, with no account.

## Context

Files: `lib/data/marks_persistence.dart`, changes to `lib/data/marks_store.dart`, tests. Use `shared_preferences` (one string key) or a single JSON file; pick the lighter option already in the project. The stored value is the versioned collection document from section 6 of the spec: `{"version": 1, "entries": {"<id>": {"mark": "owned"}}}`. Keep unknown fields on each entry when you write back, so later issues (15) can add fields with no migration, and the backup (issue 18) can carry them. Load the marks before the first list build without blocking the first frame (show the list, then apply the marks when loaded). Write on change, debounced (about 300 ms), never on the UI-critical path. An unreadable or corrupt stored value is ignored and replaced, not a crash.

## Acceptance criteria

- [ ] A test saves marks, creates a new store from the same storage (simulating a restart with the in-memory test storage of `shared_preferences`) and finds the same marks.
- [ ] A corrupt stored value gives an empty collection and no exception.
- [ ] Marks for an id that is not in the catalog are kept (the catalog may change).
- [ ] An entry with an unknown extra field is written back with that field intact.
- [ ] Writes are debounced: five quick changes cause one write (tested with a fake clock or a fake storage counter).
- [ ] Cold start is not slowed: the marks load asynchronously after the first frame. `flutter analyze` and `flutter test` pass.

## Out of scope

Cloud sync (not planned), backup export or import (issue 18), a database.
