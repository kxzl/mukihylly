import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

import '../../helpers/fake_catalog.dart';

class _Phone extends CollectionFile {
  _Phone() : super(() async => Directory.systemTemp);

  bool full = true;

  @override
  Future<void> write(String text) async {
    if (full) throw const FileSystemException('disk full');
  }
}

void main() {
  testWidgets('a second failure after a good save is told again', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final phone = _Phone();
    final store = CollectionStore(
      file: phone,
      saveDelay: const Duration(milliseconds: 500),
    )..value = const CollectionState(loaded: true);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    Future<void> save(String id) async {
      store.mark(id, Mark.owned);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
    }

    await save('a');
    expect(find.text(Strings.saveFailed), findsOneWidget);
    await tester.pump(BackupReminderHost.noticeHold);
    await tester.pumpAndSettle();
    expect(find.text(Strings.saveFailed), findsNothing);

    phone.full = false;
    await save('b');
    expect(store.saveFailed.value, isFalse);

    phone.full = true;
    await save('c');
    expect(find.text(Strings.saveFailed), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });

  testWidgets('"Not saved" does not take away the Undo of a removal', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store =
        CollectionStore(
            file: _Phone(),
            saveDelay: const Duration(milliseconds: 500),
          )
          ..value = CollectionState(
            loaded: true,
            entries: {
              'a': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12, 1),
              ),
            },
          );
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    await tester.pumpAndSettle();
    removeMark(tester.element(find.byType(Text).first), 'a');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(store.saveFailed.value, isTrue);
    // Both are said, on one slip, and it waits its 10 s again.
    expect(find.textContaining(Strings.saveFailed), findsOneWidget);
    expect(find.textContaining(Strings.toastRemovedOwned), findsOneWidget);
    await tester.pump(MotionSpecs.noteHoldUndo - const Duration(seconds: 1));
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.isOwned('a'), isTrue);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });

  testWidgets('"Not saved" stays on the next Undo slip, and goes when a save '
      'works', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final phone = _Phone();
    final entry = CollectionEntry(mark: Mark.owned, added: DateTime(2026));
    final store = CollectionStore(
      file: phone,
      saveDelay: const Duration(milliseconds: 500),
    )..value = CollectionState(loaded: true, entries: {'a': entry, 'b': entry});
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    await tester.pumpAndSettle();
    removeMark(tester.element(find.byType(Text).first), 'a');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    removeMark(tester.element(find.byType(Text).first), 'b');
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('${Strings.undoChanges(2)}\n${Strings.saveFailed}'),
      findsOneWidget,
    );

    phone.full = false;
    unawaited(store.flush());
    await tester.pump(const Duration(milliseconds: 100));
    expect(store.saveFailed.value, isFalse);
    expect(find.text(Strings.undoChanges(2)), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
