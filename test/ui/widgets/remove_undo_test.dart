import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';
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

  Future<(CollectionStore, BuildContext)> pump(WidgetTester tester) async {
    final store = fakeCollection(entries: {'alpha': full});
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
}
