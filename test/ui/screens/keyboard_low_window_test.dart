// A phone on its side with the keyboard up: the header leaves, so the field
// being typed in is over the keys.

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

const double _keys = 220;

Future<void> _pump(WidgetTester tester, String route, Size size) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(top: 24)
    ..viewPadding = const FakeViewPadding(top: 24);
  addTearDown(tester.view.reset);
  final store = fakeCollection(
    entries: {
      'alpha': CollectionEntry(
        mark: Mark.owned,
        added: DateTime(2026, 12, 1),
      ),
    },
  );
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: store,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(route);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, Finder field) async {
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  // The keyboard comes up in steps, as on a phone.
  for (var h = _keys / 4; h <= _keys; h += _keys / 4) {
    tester.view.viewInsets = FakeViewPadding(bottom: h);
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

final Finder _back = find.text(Strings.back);

void main() {
  const side = Size(800, 390);

  for (final key in ['note-input', 'value-input']) {
    testWidgets('on its side, $key is over the keyboard', (tester) async {
      await _pump(tester, AppRoutes.mug('alpha'), side);
      final field = find.byKey(ValueKey(key));
      await _type(tester, field);
      final rect = tester.getRect(field);
      expect(rect.top, greaterThanOrEqualTo(24));
      expect(rect.bottom, lessThanOrEqualTo(side.height - _keys));
      expect(_back, findsNothing);

      // Back again with the keyboard gone.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(_back, findsOneWidget);
    });
  }

  testWidgets('on its side, the search field has its result under it', (
    tester,
  ) async {
    await _pump(tester, AppRoutes.find, side);
    final field = find.byKey(const ValueKey('find-search'));
    await _type(tester, field);
    expect(tester.getRect(field).bottom, lessThanOrEqualTo(390 - _keys));
    expect(_back, findsNothing);
  });

  testWidgets('portrait keeps its header with the keyboard up', (tester) async {
    await _pump(
      tester,
      AppRoutes.mug('alpha'),
      const Size(390, 640),
    );
    await _type(tester, find.byKey(const ValueKey('note-input')));
    expect(_back, findsOneWidget);
  });
}
