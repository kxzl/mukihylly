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

      expect(find.text(Strings.collectionReadOnly), findsOneWidget);
      expect(find.text(Strings.toastOwned), findsNothing);
      expect(find.text(Strings.toastWishlist), findsNothing);
      expect(store.value.entries, isEmpty);
    }
    await tester.pumpWidget(const SizedBox());
  });
}

class _Unreadable extends CollectionFile {
  _Unreadable() : super(() async => throw const FileSystemException('I/O'));
}
