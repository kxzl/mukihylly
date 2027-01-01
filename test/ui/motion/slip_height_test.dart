// The Undo slip with everything printed under it, on small phones at Android's
// largest text.
@Timeout(Duration(seconds: 60))
library;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';

import '../../helpers/bundled_fonts.dart';

void main() {
  setUpAll(loadBundledFonts);

  for (final size in const [Size(320, 480), Size(360, 640)]) {
    testWidgets('the first line and the button show at $size', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SizedBox()),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      StickyNoteToast.show(
        context,
        message: Strings.undoChanges(2),
        actionLabel: Strings.undo,
        onAction: () {},
        keep: true,
      );
      for (final error in [
        Strings.saveFailed,
        Strings.saveDamaged,
        Strings.importLeft,
      ]) {
        StickyNoteToast.show(context, message: error, isError: true);
      }
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      // The newest warning and "Not saved"; no older one.
      final words = find.textContaining(Strings.undoChanges(2));
      expect(find.textContaining(Strings.saveFailed), findsOneWidget);
      expect(find.textContaining(Strings.importLeft), findsOneWidget);
      expect(find.textContaining(Strings.saveDamaged), findsNothing);
      final slip = tester.getRect(find.byType(StickyNoteToast));
      expect(slip.top, greaterThanOrEqualTo(0));
      expect(tester.getRect(words).top, greaterThanOrEqualTo(slip.top));
      final button = tester.getRect(find.text(Strings.undo));
      expect(button.bottom, lessThanOrEqualTo(size.height));
      expect(find.text(Strings.undo).hitTestable(), findsOneWidget);

      // What does not fit can be scrolled to.
      final scroll = find.descendant(
        of: find.byType(StickyNoteToast),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scroll).position;
      if (position.maxScrollExtent > 0) {
        await tester.drag(scroll, const Offset(0, -200));
        await tester.pump();
        expect(position.pixels, greaterThan(0));
      }
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('a slip with no button that is too high scrolls at $size', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SizedBox()),
        ),
      );
      StickyNoteToast.show(
        tester.element(find.byType(Scaffold)),
        message: List.filled(3, Strings.saveDamaged).join('\n'),
        isError: true,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        tester.getRect(find.byType(StickyNoteToast)).top,
        greaterThanOrEqualTo(0),
      );
      final scroll = find.descendant(
        of: find.byType(StickyNoteToast),
        matching: find.byType(Scrollable),
      );
      await tester.drag(scroll, const Offset(0, -200));
      await tester.pump();
      expect(
        tester.state<ScrollableState>(scroll).position.pixels,
        greaterThan(0),
      );
      await tester.pump(const Duration(seconds: 15));
    });
  }
}
