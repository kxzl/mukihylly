// The store's own swap of the whole collection, with a mark, an Undo and a page
// that come in the middle of it.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/settings/backup_actions.dart';
import 'package:mukihylly/ui/widgets/backup_reminder.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/memory_swap.dart';
import '../../helpers/series_catalog.dart';

CollectionState _mugs(List<String> ids) => CollectionState(
  loaded: true,
  entries: {
    for (final id in ids)
      id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12)),
  },
);

/// The service with nothing but the store's swap in it.
class _Service extends BackupService {
  _Service(CollectionStore store)
    : super(
        store: store,
        documents: () async => Directory.systemTemp,
        temp: () async => Directory.systemTemp,
      );

  @override
  Future<void> restoreSetAside(SetAsideCollection aside) =>
      store.restoreSetAside(aside);
}

/// The app with h1 and h2, h2 just removed with its Undo on offer.
Future<(CollectionStore, MemorySwap)> _open(WidgetTester tester) async {
  tester.view
    ..physicalSize = const Size(400, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final disk = MemorySwap();
  final store = CollectionStore(file: disk, saveDelay: const Duration(days: 1))
    ..value = _mugs(['h1', 'h2']);
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: seriesCatalog(12)),
      collection: store,
      backup: _Service(store),
    ),
  );
  await tester.pumpAndSettle();
  removeMark(_home(tester), 'h2');
  await tester.pump(const Duration(seconds: 1));
  expect(find.text(Strings.undo), findsOneWidget);
  return (store, disk);
}

BuildContext _home(WidgetTester tester) =>
    tester.element(find.byType(BackupReminderHost, skipOffstage: false));

Future<void> _second(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  for (final end in ['works', 'changes nothing', 'breaks off']) {
    testWidgets('a mark while the files swap says to wait; the swap $end', (
      tester,
    ) async {
      final (store, disk) = await _open(tester);
      var told = 0;
      store.addListener(() => told++);
      final swap = store
          .restoreSetAside(MemorySwap.aside(_mugs(['h5'])))
          .then((_) => true, onError: (_) => false);
      await tester.pump();
      expect(store.readOnly && store.swapping, isTrue);
      expect(store.marksUnknown || store.staysReadOnly, isFalse);

      toggleMark(_home(tester), 'h3', Mark.owned);
      await _second(tester);
      expect(find.textContaining(Strings.mugsBusy), findsOneWidget);
      expect(store.value.ownedIds.toSet(), {'h1'});
      // A page drawn now does not say that the mugs could not be read.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(navigator.pushNamed(AppRoutes.missing));
      await _second(tester);
      expect(find.textContaining(Strings.collectionReadOnly), findsNothing);
      navigator.pop();
      await _second(tester);

      told = 0;
      switch (end) {
        case 'works':
          disk.moved.complete(true);
        case 'changes nothing':
          disk.moved.completeError(const FileSystemException('no'));
        case _:
          disk.moved.complete(false);
      }
      expect(await swap, end == 'works');
      expect(told, 1);
      expect(store.swapping, isFalse);
      expect(store.swapCount, end == 'works' ? 1 : 0);
      expect(store.readOnly, end == 'breaks off');
      expect(store.staysReadOnly, end == 'breaks off');
      expect(store.marksUnknown, isFalse);

      await _second(tester);
      await tester.tap(find.text(Strings.undo));
      await _second(tester);
      expect(store.value.ownedIds.toSet(), switch (end) {
        'works' => {'h5'},
        'changes nothing' => {'h1', 'h2'},
        _ => {'h1'},
      });
      toggleMark(_home(tester), 'h3', Mark.owned);
      await _second(tester);
      expect(store.value.isOwned('h3'), end != 'breaks off');
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('bringing mugs back: nothing can be tapped until the swap '
        '$end', (tester) async {
      final (store, disk) = await _open(tester);
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushNamed(AppRoutes.safe),
      );
      await _second(tester);
      final back = bringBack(
        tester.element(find.byType(PencilButton).first),
        MemorySwap.aside(_mugs(['h5'])),
        done: Strings.undoRestoreDone,
      );
      await _second(tester);
      expect(store.swapping, isTrue);
      expect(find.text(Strings.importWorking), findsOneWidget);
      expect(find.text(Strings.undo), findsNothing);
      expect(find.text(Strings.copyNow).hitTestable(), findsNothing);
      // Neither Back nor a tap outside closes the note.
      await tester.binding.handlePopRoute();
      await tester.tapAt(const Offset(2, 2));
      await _second(tester);
      expect(find.text(Strings.importWorking), findsOneWidget);

      switch (end) {
        case 'works':
          disk.moved.complete(true);
        case 'changes nothing':
          disk.moved.completeError(const FileSystemException('no'));
        case _:
          disk.moved.complete(false);
      }
      expect(await back, end == 'works');
      await _second(tester);
      expect(find.text(Strings.importWorking), findsNothing);
      expect(
        find.textContaining(switch (end) {
          'works' => Strings.undoRestoreDone,
          'changes nothing' => Strings.restoreAsideFailed,
          _ => Strings.collectionMoveFailed,
        }),
        findsWidgets,
      );
      // Only an Undo that still does something is on offer.
      expect(
        find.text(Strings.undo),
        end == 'changes nothing' ? findsOneWidget : findsNothing,
      );
      expect(store.undoHolds.holds('h2'), end == 'changes nothing');
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpWidget(const SizedBox());
    });
  }
}
