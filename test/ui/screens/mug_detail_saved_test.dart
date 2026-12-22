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

import '../../helpers/fake_catalog.dart';

class _Phone extends CollectionFile {
  _Phone() : super(() async => Directory.systemTemp);

  bool full = false;
  String written = '';

  @override
  Future<void> write(String text) async {
    if (full) throw const FileSystemException('disk full');
    written = text;
  }
}

Finder _saved(String field) => find.byKey(ValueKey('saved-$field'));
bool _shown(WidgetTester tester, String field) => tester
    .widget<Visibility>(
      find.ancestor(of: _saved(field), matching: find.byType(Visibility)).first,
    )
    .visible;

Future<(CollectionStore, _Phone)> _open(WidgetTester tester) async {
  tester.view
    ..physicalSize = const Size(400, 3000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final id = sampleCatalog().mugs.first.id;
  final phone = _Phone();
  final store =
      CollectionStore(file: phone, retryDelay: const Duration(days: 1))
        ..value = CollectionState(
          loaded: true,
          entries: {
            id: CollectionEntry(mark: Mark.owned, added: DateTime(2026)),
          },
        );
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(AppRoutes.mug(id));
  await tester.pumpAndSettle();
  return (store, phone);
}

void main() {
  for (final (field, input) in [
    ('note', 'note-input'),
    ('value', 'value-input'),
  ]) {
    testWidgets('"Saved" comes under the $field once it is on the phone', (
      tester,
    ) async {
      final (_, phone) = await _open(tester);
      expect(_shown(tester, field), isFalse);
      await tester.enterText(find.byKey(ValueKey(input)), '12');
      await tester.pump(const Duration(seconds: 1));
      expect(_shown(tester, field), isFalse, reason: 'still typing');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(phone.written, contains('12'));
      expect(_shown(tester, field), isTrue);
      expect(find.text(Strings.fieldSaved), findsNWidgets(2));
      final handle = tester.ensureSemantics();
      await tester.pump();
      expect(
        tester.getSemantics(_saved(field)),
        isSemantics(label: Strings.fieldSaved, isLiveRegion: true),
      );
      // Typed again: gone at once, and said only once per visit.
      await tester.enterText(find.byKey(ValueKey(input)), '123');
      await tester.pump();
      expect(_shown(tester, field), isFalse);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(_shown(tester, field), isTrue);
      expect(
        tester.getSemantics(_saved(field)),
        isSemantics(label: Strings.fieldSaved, isLiveRegion: false),
      );
      handle.dispose();
    });

    testWidgets('a failed save of the $field never says "Saved"', (
      tester,
    ) async {
      final (store, phone) = await _open(tester);
      phone.full = true;
      await tester.enterText(find.byKey(ValueKey(input)), '12');
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
        expect(_shown(tester, field), isFalse);
      }
      expect(store.saveFailed.value, isTrue);
      await tester.pumpAndSettle(const Duration(seconds: 30));
    });
  }
}
