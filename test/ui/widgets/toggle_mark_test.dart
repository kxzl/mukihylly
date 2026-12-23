import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

import '../../helpers/fake_catalog.dart';

/// What a tap on a mark says when nothing can be saved (review of PR 201).
void main() {
  Future<BuildContext> pumpHome(
    WidgetTester tester,
    CollectionStore store,
  ) async {
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    await tester.pump();
    addTearDown(store.dispose);
    return tester.element(find.byType(HomeScreen));
  }

  Future<void> settleNote(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('a read-only session says why and keeps nothing', (tester) async {
    final store = CollectionStore(file: _Unreadable());
    await tester.runAsync(store.load);
    expect(store.readOnly, isTrue);
    final context = await pumpHome(tester, store);

    for (final mark in Mark.values) {
      toggleMark(context, 'a', mark);
      await settleNote(tester);

      // The card on the shelf says it, and the tap is answered with a slip.
      expect(find.text(Strings.collectionReadOnly), findsNWidgets(2));
      expect(find.text(Strings.toastOwned), findsNothing);
      expect(find.text(Strings.toastWishlist), findsNothing);
      expect(store.value.entries, isEmpty);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('while saves fail a mark does not say it is on the shelf', (
    tester,
  ) async {
    final file = _FullPhone();
    final store = CollectionStore(file: file)
      ..value = const CollectionState(loaded: true);
    final context = await pumpHome(tester, store);
    toggleMark(context, 'a', Mark.owned);
    await tester.pump(store.saveDelay);
    await settleNote(tester);
    expect(find.text(Strings.saveFailed), findsOneWidget);

    toggleMark(context, 'b', Mark.owned);
    await settleNote(tester);
    expect(find.text(Strings.saveFailed), findsOneWidget);
    expect(find.text(Strings.toastOwned), findsNothing);
    expect(store.value.isOwned('b'), isTrue, reason: 'kept for the next try');

    // There is room again.
    file.full = false;
    await store.flush();
    toggleMark(context, 'c', Mark.owned);
    await settleNote(tester);
    expect(find.text(Strings.toastOwned), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the not-saved note comes back on resume while saves fail', (
    tester,
  ) async {
    final file = _FullPhone();
    final store = CollectionStore(file: file)
      ..value = const CollectionState(loaded: true);
    await pumpHome(tester, store);
    Future<void> leaveAndReturn() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await settleNote(tester);
      }
    }

    store.mark('a', Mark.owned);
    await tester.pump(store.saveDelay);
    await settleNote(tester);
    expect(find.text(Strings.saveFailed), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text(Strings.saveFailed), findsNothing);

    await leaveAndReturn();
    expect(find.text(Strings.saveFailed), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();

    file.full = false;
    await store.flush();
    await leaveAndReturn();
    expect(find.text(Strings.saveFailed), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}

/// A phone with no space left, until [full] is set to false.
class _FullPhone extends CollectionFile {
  _FullPhone() : super(() async => Directory.systemTemp);

  bool full = true;

  @override
  Future<void> write(String text) async {
    if (full) throw const FileSystemException('disk full');
  }
}

class _Unreadable extends CollectionFile {
  _Unreadable() : super(() async => throw const FileSystemException('I/O'));
}
