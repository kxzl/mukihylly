// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/book/book.dart';

import 'screens/mug_detail_screen_test.dart' show entry, pumpDetail;
import '../helpers/fake_catalog.dart';

void main() {
  final bird = find.byType(BookGag);

  for (final (name, size, shown) in [
    ('upright', const Size(400, 900), findsOneWidget),
    ('sideways', const Size(850, 380), findsNothing),
  ]) {
    testWidgets('$name: the bird does not sit on a small mug, and the status '
        'bar has paper behind it', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1
        ..padding = const FakeViewPadding(top: 28);
      addTearDown(tester.view.reset);
      await pumpDetail(
        tester,
        'alpha',
        store: fakeCollection(entries: {'alpha': entry(Mark.owned)}),
      );
      expect(bird, shown);
      final paper = find.byKey(const ValueKey('status-bar-paper'));
      expect(tester.getRect(paper).top, 0);
      expect(tester.getSize(paper).height, 28);
      // Solid paper, not only its print: the scenery must not show through.
      expect(
        find.descendant(
          of: paper,
          matching: find.byWidgetPredicate(
            (w) => w is ColoredBox && w.color.a == 1,
          ),
        ),
        findsOneWidget,
      );
    });
  }
}
