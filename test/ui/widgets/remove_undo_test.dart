@Timeout(Duration(seconds: 60))
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

/// Undo outside the mug page: the note of a list or a menu.
void main() {
  final full = CollectionEntry(
    mark: Mark.owned,
    added: DateTime(2025, 3, 4),
    value: 42.5,
    currency: 'NOK',
    duplicates: 2,
    everOwned: true,
    note: 'From the flea market',
    photo: 'photos/alpha.png',
    photoAt: 1,
  );

  final bare = CollectionEntry(mark: Mark.owned, added: DateTime(2025, 5, 6));

  Future<(CollectionStore, BuildContext)> pump(WidgetTester tester) async {
    final store = fakeCollection(entries: {'alpha': full, 'beta': bare});
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: fixtureCatalog()),
        collection: store,
      ),
    );
    await tester.pumpAndSettle();
    return (store, tester.element(find.byType(Navigator)));
  }

  /// A context inside the app's overlay, as a list or a menu has.
  BuildContext inside(WidgetTester tester) =>
      tester.element(find.byType(Text).first);

  testWidgets('the removed note stays 10 s and holds the photo till it goes', (
    tester,
  ) async {
    final (store, _) = await pump(tester);
    removeMark(inside(tester), 'alpha');
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.photoRemoveConfirm));
    await tester.pumpAndSettle();
    expect(store.undoHolds.holds('alpha'), isTrue);
    await tester.pump(MotionSpecs.noteHoldUndo - const Duration(seconds: 1));
    expect(find.text(Strings.undo), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text(Strings.undo), findsNothing);
    expect(store.undoHolds.holds('alpha'), isFalse);
  });

  testWidgets('an owned mug moved to the wishlist can be taken back', (
    tester,
  ) async {
    final (store, _) = await pump(tester);
    toggleMark(inside(tester), 'alpha', Mark.wishlist);
    await tester.pumpAndSettle();
    expect(store.value.markOf('alpha'), Mark.wishlist);
    expect(find.text(Strings.movedToWishlist), findsOneWidget);

    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('alpha'), full);
  });

  /// Removes alpha (asked first), then beta a second later (not asked).
  Future<void> removeBoth(WidgetTester tester) async {
    removeMark(inside(tester), 'alpha');
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.photoRemoveConfirm));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    removeMark(inside(tester), 'beta');
    await tester.pumpAndSettle();
  }

  testWidgets('a second removal does not end the first Undo', (tester) async {
    final (store, _) = await pump(tester);
    await removeBoth(tester);
    expect(store.undoHolds.holds('alpha'), isTrue);
    expect(store.undoHolds.holds('beta'), isTrue);
    // One slip, and it says what its button does.
    expect(find.text(Strings.undo), findsOneWidget);
    expect(find.text(Strings.undoChanges(2)), findsOneWidget);
    // A full 10 s again, so alpha has had at least its own.
    await tester.pump(MotionSpecs.noteHoldUndo - const Duration(seconds: 1));
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('alpha'), full);
    expect(store.value.entryOf('beta'), bare);
    expect(store.undoHolds.holds('alpha'), isFalse);
    expect(store.undoHolds.holds('beta'), isFalse);
  });

  testWidgets('the Undo of two removals goes after its 10 s', (tester) async {
    final (store, _) = await pump(tester);
    await removeBoth(tester);
    await tester.pump(MotionSpecs.noteHoldUndo + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(Strings.undo), findsNothing);
    expect(store.undoHolds.holds('alpha'), isFalse);
    expect(store.undoHolds.holds('beta'), isFalse);
  });

  testWidgets('a mark with no Undo of its own leaves the Undo up', (
    tester,
  ) async {
    final (store, _) = await pump(tester);
    removeMark(inside(tester), 'beta');
    await tester.pumpAndSettle();
    toggleMark(inside(tester), 'gamma', Mark.owned);
    await tester.pumpAndSettle();
    // The mark made under the slip is said on it, with its mug's name.
    expect(
      find.text(
        '${Strings.toastRemovedOwned}\n${Strings.toastOwnedName('Gamma Mug')}',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('beta'), bare);
    expect(store.value.isOwned('gamma'), isTrue);
  });

  testWidgets('marking one removed mug again keeps the Undo of the other', (
    tester,
  ) async {
    final (store, _) = await pump(tester);
    await removeBoth(tester);
    toggleMark(inside(tester), 'beta', Mark.owned);
    await tester.pumpAndSettle();
    expect(store.value.entryOf('beta'), bare);
    expect(store.undoHolds.holds('beta'), isFalse);
    // The mark made under the slip is said on it, with its mug's name.
    expect(
      find.text(
        '${Strings.toastRemovedOwned}\n${Strings.toastOwnedName('Beta Mug')}',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('alpha'), full);
  });

  testWidgets('the page of the earlier removed mug takes over its Undo', (
    tester,
  ) async {
    final (store, _) = await pump(tester);
    await removeBoth(tester);
    Navigator.of(tester.element(find.byType(Text).first))
        .pushNamed(AppRoutes.mug('alpha'));
    await tester.pumpAndSettle();
    final undo = find.byKey(const ValueKey('page-undo'));
    await tester.ensureVisible(undo);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(store.value.entryOf('alpha'), full);
  });

  testWidgets('a screen reader hears how many changes its Undo takes back', (
    tester,
  ) async {
    // Tall, so the slip that stays up lies clear of the question's buttons.
    tester.view
      ..physicalSize = const Size(400, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final (store, _) = await pump(tester);

    /// What the slip reads out, and it is read out as it changes.
    void expectHeard(String text) {
      final slip = find.bySemanticsLabel(text);
      expect(slip, findsOneWidget, reason: text);
      expect(
        tester.getSemantics(slip),
        isSemantics(label: text, isLiveRegion: true),
      );
      expect(find.text(text), findsOneWidget, reason: 'and it is printed');
    }

    removeMark(inside(tester), 'beta');
    await tester.pumpAndSettle();
    expectHeard(Strings.toastRemovedOwned);

    toggleMark(inside(tester), 'gamma', Mark.wishlist);
    await tester.pumpAndSettle();
    removeMark(inside(tester), 'gamma');
    await tester.pumpAndSettle();
    expectHeard(Strings.undoChanges(2));
    expect(find.bySemanticsLabel(Strings.toastRemovedOwned), findsNothing);

    removeMark(inside(tester), 'alpha');
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.photoRemoveConfirm));
    await tester.pumpAndSettle();
    expectHeard(Strings.undoChanges(3));

    // Words printed under the slip leave the number in front.
    StickyNoteToast.show(inside(tester), message: Strings.saveFailed);
    await tester.pumpAndSettle();
    expectHeard('${Strings.undoChanges(3)}\n${Strings.saveFailed}');

    // One mug marked again: the number follows.
    toggleMark(inside(tester), 'beta', Mark.owned);
    await tester.pumpAndSettle();
    expectHeard(
      '${Strings.undoChanges(2)}\n${Strings.toastOwnedName('Beta Mug')}',
    );
    expect(store.value.isOwned('beta'), isTrue);

    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('alpha'), full);
    expect(store.value.markOf('gamma'), Mark.wishlist);
    handle.dispose();
  });
}
