// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs Flutter's three accessibility guidelines on what is on screen: tap
/// targets of 48 dp, a label on every tap target, and text contrast. With
/// [pages] above 1 it scrolls the first scrollable by a page and checks again,
/// so rows that a lazy list builds late are checked too. Needs semantics on
/// (`tester.ensureSemantics()`), and the caller disposes the handle.
///
/// [contrast] is false for the size steps above Normal: the contrast guideline
/// reads the pixels under each node's rect without the zoom of `UiScale`, so
/// at Extra large it samples paper beside the text and reports false misses
/// (checked by eye on a screenshot: the text there is ink on paper, 12:1).
Future<void> expectAccessible(
  WidgetTester tester, {
  int pages = 1,
  bool contrast = true,
}) async {
  for (var page = 0; page < pages; page++) {
    if (page > 0) {
      final scrollable = find.byType(Scrollable);
      if (scrollable.evaluate().isEmpty) return;
      await tester.drag(scrollable.first, const Offset(0, -560));
      await tester.pumpAndSettle();
    }
    await expectLater(
      tester,
      meetsGuideline(androidTapTargetGuideline),
      reason: 'tap size, page $page',
    );
    await expectLater(
      tester,
      meetsGuideline(labeledTapTargetGuideline),
      reason: 'labels, page $page',
    );
    if (contrast) {
      await expectLater(
        tester,
        meetsGuideline(textContrastGuideline),
        reason: 'contrast, page $page',
      );
    }
  }
}
