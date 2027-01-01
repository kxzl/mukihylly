// A slip with much to say, on small phones with large text, in every language:
// it takes half the screen at most, its button shows whole, and what does not
// fit can be scrolled to.
@Timeout(Duration(seconds: 60))
library;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';

final _slip = find.byType(StickyNoteToast);
final _words = find.descendant(of: _slip, matching: find.byType(Scrollable));

void main() {
  setUpAll(loadBundledFonts);

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    for (final size in const [Size(320, 480), Size(360, 640)]) {
      for (final scale in [1.3, 2.0]) {
        final at = '$language, ${size.width} x ${size.height}, text $scale';
        var taps = 0;

        Future<BuildContext> open(WidgetTester tester) async {
          tester.view
            ..physicalSize = size
            ..devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          L10n.setLanguage(language);
          addTearDown(() => L10n.setLanguage('en'));
          addTearDown(tester.view.reset);
          addTearDown(
            tester.platformDispatcher.clearTextScaleFactorTestValue,
          );
          taps = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                body: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          );
          return tester.element(find.byType(Scaffold));
        }

        /// Half the screen at most, the page above it takes taps, a line of
        /// the words shows and the last one can be reached.
        Future<void> expectFits(
          WidgetTester tester, {
          required bool scrolls,
        }) async {
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          await tester.pump();
          expect(tester.takeException(), isNull);
          final slip = tester.getRect(_slip);
          expect(slip.height, lessThanOrEqualTo(size.height / 2));
          expect(slip.bottom, lessThanOrEqualTo(size.height));
          await tester.tapAt(Offset(size.width / 2, slip.top - 8));
          expect(taps, 1);
          expect(tester.getSize(_words).height, greaterThan(20 * scale));
          final position = tester.state<ScrollableState>(_words).position;
          if (scrolls) expect(position.maxScrollExtent, greaterThan(0));
          if (position.maxScrollExtent == 0) return;
          for (var i = 0; i < 40; i++) {
            await tester.drag(_words, const Offset(0, -60));
            await tester.pump();
          }
          expect(position.pixels, position.maxScrollExtent);
        }

        void expectButton(WidgetTester tester, String label) {
          final button = tester.getRect(
            find.widgetWithText(PencilButton, label),
          );
          final slip = tester.getRect(_slip);
          expect(button.top, greaterThanOrEqualTo(slip.top));
          expect(button.bottom, lessThanOrEqualTo(slip.bottom));
          expect(button.height, greaterThanOrEqualTo(AppSizes.tap));
          expect(find.text(label).hitTestable(), findsOneWidget);
        }

        testWidgets('Undo with errors under it: $at', (tester) async {
          final context = await open(tester);
          StickyNoteToast.show(
            context,
            message: Strings.undoChanges(2),
            actionLabel: Strings.undo,
            onAction: () {},
            keep: true,
          );
          for (final (error, about) in [
            (Strings.saveFailed, SlipTopic.save),
            (Strings.saveDamaged, SlipTopic.copy),
            (Strings.importLeft, SlipTopic.restore),
          ]) {
            StickyNoteToast.show(
              context,
              message: error,
              isError: true,
              about: about,
            );
          }
          await expectFits(tester, scrolls: scale == 2);
          // The newest error and "Not saved"; no older one.
          expect(find.textContaining(Strings.saveFailed), findsOneWidget);
          expect(find.textContaining(Strings.importLeft), findsOneWidget);
          expect(find.textContaining(Strings.saveDamaged), findsNothing);
          expectButton(tester, Strings.undo);
          await tester.pump(const Duration(seconds: 15));
        });

        testWidgets('"Try again" under a long error: $at', (tester) async {
          StickyNoteToast.show(
            await open(tester),
            message: Strings.saveDamaged,
            isError: true,
            actionLabel: Strings.scanRetry,
            onAction: () {},
          );
          await expectFits(tester, scrolls: false);
          expectButton(tester, Strings.scanRetry);
          await tester.pump(const Duration(seconds: 15));
        });

        testWidgets('errors with no button: $at', (tester) async {
          StickyNoteToast.show(
            await open(tester),
            message: List.filled(4, Strings.saveDamaged).join('\n'),
            isError: true,
          );
          await expectFits(tester, scrolls: true);
          await tester.pump(const Duration(seconds: 15));
        });
      }
    }
  }
}
