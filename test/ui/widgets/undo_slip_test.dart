// The one Undo slip of lists and menus: what joins it, and what it takes back.
@Timeout(Duration(seconds: 60))
library;

import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/series_catalog.dart';

final _day = DateTime(2026, 12, 1);
CollectionEntry _own({String? note, String? photo}) =>
    CollectionEntry(mark: Mark.owned, added: _day, note: note, photo: photo);
CollectionEntry _wish({String? note}) =>
    CollectionEntry(mark: Mark.wishlist, added: _day, note: note);

/// A store whose collection can be swapped with no disk work: a real restore
/// never ends inside the fake clock of a widget test.
class _Swappable extends CollectionStore {
  _Swappable()
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      );

  int swaps = 0;

  @override
  int get swapCount => swaps;

  void swapIn(CollectionState state) {
    swaps++;
    value = state;
  }
}

Future<CollectionStore> _open(
  WidgetTester tester,
  Map<String, CollectionEntry> entries, {
  String? route,
  Size size = const Size(400, 900),
  CollectionStore? into,
  int mugs = 12,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = into ?? fakeCollection(entries: entries);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: seriesCatalog(mugs)),
      collection: store,
    ),
  );
  if (route != null) {
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
  }
  await tester.pumpAndSettle();
  return store;
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _undo(WidgetTester tester) async {
  await tester.tap(find.text(Strings.undo));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('filling in a series: one Undo takes back the last add only', (
    tester,
  ) async {
    final store = await _open(tester, {}, route: AppRoutes.series(harbour));
    for (var i = 0; i < 5; i++) {
      await _tap(tester, _key('h$i'));
      await _tap(tester, _key('card-have'));
      await tester.pump(const Duration(seconds: 3));
    }
    await _undo(tester);
    expect(store.value.ownedIds.toSet(), {'h0', 'h1', 'h2', 'h3'});
  });

  testWidgets(
    'an add while removals are on offer joins them, one add at most',
    (tester) async {
      final store = await _open(tester, {
        'h6': _own(),
        'h7': _own(),
      }, route: AppRoutes.series(harbour));
      removeMark(tester.element(find.byType(Text).first), 'h6');
      await tester.pumpAndSettle();
      removeMark(tester.element(find.byType(Text).first), 'h7');
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await _tap(tester, _key('h$i'));
        await _tap(tester, _key('card-have'));
      }
      expect(find.text(Strings.undoChanges(3)), findsOneWidget);
      await _undo(tester);
      expect(store.value.ownedIds.toSet(), {'h0', 'h1', 'h6', 'h7'});
    },
  );

  for (final removed in [
    _wish(note: 'from mum'),
    _own(note: 'from mum', photo: 'photos/h1.png'),
  ]) {
    testWidgets('remove, add again, Undo the add: nothing of it is lost '
        '(${removed.mark.name})', (tester) async {
      final store = await _open(tester, {
        'h1': removed,
      }, route: AppRoutes.series(harbour));
      removeMark(tester.element(find.byType(Text).first), 'h1');
      await tester.pumpAndSettle();
      await _tap(tester, find.text(Strings.photoRemoveConfirm));
      await _tap(tester, _key('h1'));
      await _tap(tester, _key('card-have'));
      await _undo(tester);
      expect(store.value.entryOf('h1'), removed);
    });
  }

  testWidgets('Find: remove, add again, Undo keeps the note', (tester) async {
    final removed = _wish(note: 'from mum');
    final store = await _open(tester, {'h1': removed}, route: AppRoutes.find);
    await tester.enterText(find.byType(EditableText), 'Rope and Anchor');
    await tester.pumpAndSettle();
    removeMark(tester.element(find.byType(EditableText)), 'h1');
    await tester.pumpAndSettle();
    await _tap(tester, find.text(Strings.photoRemoveConfirm));
    await _tap(tester, _key('have-h1'));
    await _tap(tester, _key('undo-h1'));
    expect(store.value.entryOf('h1'), removed);
  });

  testWidgets('an Undo never puts a mug into another collection', (
    tester,
  ) async {
    final swappable = _Swappable()
      ..value = CollectionState(
        loaded: true,
        entries: {'h1': _own(), 'h2': _own()},
      );
    addTearDown(swappable.dispose);
    final store = await _open(tester, {}, into: swappable);
    removeMark(tester.element(find.byType(Text).first), 'h1');
    await tester.pumpAndSettle();
    swappable.swapIn(CollectionState(loaded: true, entries: {'h5': _own()}));
    await tester.pumpAndSettle();
    await _undo(tester);
    expect(store.value.ownedIds.toSet(), {'h5'});
    // Nor does a later removal bring the old one along, or keep its photo.
    removeMark(tester.element(find.byType(Text).first), 'h5');
    await tester.pumpAndSettle();
    expect(find.text(Strings.toastRemovedOwned), findsOneWidget);
    expect(store.undoHolds.holds('h1'), isFalse);
  });

  testWidgets('a plain add under an Undo slip is said, with its name, also to '
      'a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _open(tester, {'h0': _own()});
    BuildContext inside() => tester.element(find.byType(Text).first);
    removeMark(inside(), 'h0');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 5));
    for (final (mugId, mark, words) in [
      ('h4', Mark.owned, Strings.toastOwnedName('Fish Market Saturday')),
      ('h5', Mark.wishlist, Strings.toastWishlistName('Lamp in the Fog')),
    ]) {
      toggleMark(inside(), mugId, mark);
      await tester.pumpAndSettle();
      final all = '${Strings.toastRemovedOwned}\n$words';
      expect(find.text(all), findsOneWidget);
      expect(find.bySemanticsLabel(all), findsOneWidget);
      expect(find.text(Strings.undo), findsOneWidget);
    }
    handle.dispose();
  });

  testWidgets('a round number under an Undo slip is stamped on it', (
    tester,
  ) async {
    // All in the list of mugs: only those count.
    final store = await _open(tester, {
      for (var i = 3; i < 27; i++) 'h$i': _own(),
      'h1': _own(),
    }, mugs: 30);
    BuildContext inside() => tester.element(find.byType(Text).first);
    removeMark(inside(), 'h1');
    await tester.pumpAndSettle();
    toggleMark(inside(), 'h2', Mark.owned);
    await tester.pumpAndSettle();
    expect(find.text(Strings.stampNumber(25)), findsOneWidget);
    expect(find.text(Strings.undo), findsOneWidget);
    expect(store.value.settings.stampedMilestone, 25);
  });

  testWidgets('a question on a small screen: the slip is out of its way, and '
      'the Undo comes back', (tester) async {
    final store = await _open(tester, {
      'h1': _own(),
      'h2': _own(),
      'h3': _own(note: 'x'),
    }, size: const Size(320, 480));
    BuildContext inside() => tester.element(find.byType(Text).first);
    removeMark(inside(), 'h1');
    await tester.pumpAndSettle();
    removeMark(inside(), 'h3');
    await tester.pumpAndSettle();
    expect(find.text(Strings.undo), findsNothing);
    // The time stands still while the question is open.
    await tester.pump(const Duration(minutes: 1));
    await tester.tap(find.text(Strings.photoCancel));
    await tester.pumpAndSettle();
    expect(find.text(Strings.photoCancel), findsNothing);
    expect(store.value.isOwned('h3'), isTrue);
    await _undo(tester);
    expect(store.value.isOwned('h1'), isTrue);
  });

  testWidgets('the mug page\'s own Undo ends when the mugs are swapped', (
    tester,
  ) async {
    final store = _Swappable()
      ..value = CollectionState(loaded: true, entries: {'h3': _own()});
    await _open(tester, {}, into: store, route: AppRoutes.mug('h3'));
    await _tap(tester, _key('remove-from-shelf'));
    expect(_key('page-undo'), findsOneWidget);

    store.swapIn(CollectionState(loaded: true, entries: {'h5': _own()}));
    // Tapped before the page is drawn again, while the button is still there.
    await tester.tap(_key('page-undo'));
    expect(store.value.ownedIds.toSet(), {'h5'});
    await tester.pumpAndSettle();

    expect(_key('page-undo'), findsNothing);
    expect(store.value.ownedIds.toSet(), {'h5'});
    // The removal's save is still booked.
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
}
