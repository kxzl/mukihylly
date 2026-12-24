// A removal that would lose something the user made asks first, by every way
// a mug can be removed. A bare mug goes at once, with Undo.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/toggle_mark.dart';

import '../../helpers/answers.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

void main() {
  CollectionEntry entry({
    Mark mark = Mark.owned,
    String? note,
    String? photo,
    int duplicates = 0,
    num? value,
    OwnedSince since = const OwnedSince.app(),
  }) => CollectionEntry(
    mark: mark,
    added: DateTime(2026, 12, 1),
    note: note,
    photo: photo,
    photoAt: photo == null ? null : 1,
    duplicates: duplicates,
    value: value,
    since: since,
  );

  Future<CollectionStore> pump(
    WidgetTester tester,
    CollectionEntry start,
  ) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection(entries: {'alpha': start});
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: fixtureCatalog()),
        collection: store,
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  BuildContext inside(WidgetTester tester) =>
      tester.element(find.byType(Text).first);

  String asked(WidgetTester tester) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byType(PencilNoteDialog),
          matching: find.byType(Text),
        ),
      )
      .map((t) => t.data ?? '')
      .join('\n');

  for (final (name, start, line) in [
    ('a note', entry(note: 'n'), () => Strings.removeLosesNote),
    (
      'a photo',
      entry(photo: 'photos/alpha.png'),
      () => Strings.removeLosesPhoto,
    ),
    ('two pieces', entry(duplicates: 1), () => Strings.removeLosesCount(2)),
    ('an own value', entry(value: 5), () => Strings.removeLosesValue),
    (
      'a chosen date',
      entry(since: const OwnedSince.inYear(2001)),
      () => Strings.ownedWhen,
    ),
  ]) {
    testWidgets('$name: asked first, named, and Cancel keeps all', (
      tester,
    ) async {
      final store = await pump(tester, start);
      removeMark(inside(tester), 'alpha');
      await tester.pumpAndSettle();
      expectAnswers(
        tester,
        red: Strings.photoCancel,
        white: Strings.photoRemoveConfirm,
        no: Strings.photoCancel,
      );
      expect(asked(tester), contains('• ${line()}'));
      expect('•'.allMatches(asked(tester)), hasLength(1));
      await tester.tap(find.text(Strings.photoCancel));
      await tester.pumpAndSettle();
      expect(store.value.entryOf('alpha'), same(start));
    });
  }

  testWidgets('yes removes it, and the note still has Undo', (tester) async {
    final start = entry(note: 'n');
    final store = await pump(tester, start);
    removeMark(inside(tester), 'alpha');
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.photoRemoveConfirm));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('alpha'), isNull);
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('alpha'), same(start));
  });

  testWidgets('a bare mug goes at once', (tester) async {
    final store = await pump(tester, entry());
    removeMark(inside(tester), 'alpha');
    await tester.pumpAndSettle();
    expect(find.byType(PencilNoteDialog), findsNothing);
    expect(store.value.entryOf('alpha'), isNull);
    expect(find.text(Strings.undo), findsOneWidget);
  });

  for (final mark in Mark.values) {
    testWidgets('the mug page asks too (${mark.name})', (tester) async {
      final store = await pump(tester, entry(mark: mark, note: 'n'));
      AppRoutes.openMug(inside(tester), 'alpha');
      await tester.pumpAndSettle();
      final button = mark == Mark.owned
          ? find.byKey(const ValueKey('remove-from-shelf'))
          : find.text(Strings.wishRemove);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(PencilNoteDialog), findsOneWidget);
      await tester.tap(find.text(Strings.photoCancel));
      await tester.pumpAndSettle();
      expect(store.value.markOf('alpha'), mark);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.photoRemoveConfirm));
      await tester.pumpAndSettle();
      expect(store.value.entryOf('alpha'), isNull);
    });
  }
}
