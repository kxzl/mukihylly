// A session that saves nothing: the mug page says so and keeps the old values.
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';

import 'mug_detail_screen_test.dart';

class _LockedStore extends CollectionStore {
  _LockedStore()
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      );

  @override
  bool get readOnly => true;
}

void main() {
  final note = find.text(Strings.collectionReadOnly);

  Future<void> open(WidgetTester tester) async {
    final store = _LockedStore()
      ..value = CollectionState(
        loaded: true,
        entries: {
          'alpha': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 1),
            value: 25,
            note: 'from aunt',
            duplicates: 1,
          ),
        },
      );
    await pumpDetail(tester, 'alpha', store: store);
  }

  Future<void> tapAt(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump(const Duration(milliseconds: 600));
  }

  for (final (name, field, old) in [
    ('value', valueField, '25'),
    ('note', noteField, 'from aunt'),
  ]) {
    testWidgets('the $name field says why and takes no input', (tester) async {
      await open(tester);
      await tapAt(tester, field);
      expect(note, findsOneWidget);
      final text = tester.widget<TextField>(field);
      expect(text.readOnly, isTrue);
      expect(text.controller!.text, old);
      await tester.pumpAndSettle(const Duration(seconds: 6));
    });
  }

  for (final (name, finder) in [
    ('plus', more),
    ('minus', fewer),
    ('date button', find.byKey(const ValueKey('owned-since-edit'))),
    ('date row', ownedRow),
    ('remove', removeLine),
  ]) {
    testWidgets('$name says why and changes nothing', (tester) async {
      await open(tester);
      await tapAt(tester, finder);
      expect(note, findsOneWidget);
      expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
        isFalse,
      );
      expect(find.byKey(const ValueKey('removed-card')), findsNothing);
      expect(tester.widget<Text>(howMany).data, '2');
      await tester.pumpAndSettle(const Duration(seconds: 6));
    });
  }
}
