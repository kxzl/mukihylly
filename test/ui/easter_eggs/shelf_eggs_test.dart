// The colophon at the end of a long shelf, the bookplate and the sign on the
// real Home, at every UI size.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';

import '../../helpers/fake_catalog.dart';

CollectionEntry _owned() =>
    CollectionEntry(mark: Mark.owned, added: DateTime(2026, 1, 1));

Future<void> _open(
  WidgetTester tester, {
  required int mugs,
  UiSize size = UiSize.normal,
  bool reduced = false,
  double height = 800,
}) async {
  tester.view
    ..physicalSize = Size(400, height)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final catalog = sampleCatalog();
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: catalog),
      collection: fakeCollection(
        entries: {for (final m in catalog.mugs.take(mugs)) m.id: _owned()},
        settings: AppSettings(
          uiSize: size,
          motion: reduced ? MotionSetting.reduced : MotionSetting.system,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _toEnd(WidgetTester tester) async {
  final position = tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position;
  position.jumpTo(position.maxScrollExtent);
  await tester.pumpAndSettle();
}

void main() {
  group('colophon', () {
    testWidgets('a long shelf ends with a mug, a line and "Fin."', (
      tester,
    ) async {
      await _open(tester, mugs: 12);
      expect(find.text(Strings.colophonFin), findsNothing, reason: 'not yet');
      await _toEnd(tester);
      expect(find.text(Strings.colophonFin), findsOneWidget);
      expect(find.text(Strings.colophonEnd), findsOneWidget);
      expect(find.text(Strings.colophonPrint), findsOneWidget);
      // On the page, above the tabs, not under them.
      final tabs = tester.getRect(find.byType(BookTabs).first);
      expect(
        tester.getRect(find.text(Strings.colophonPrint)).bottom,
        lessThan(tabs.top + 1),
      );
    });

    testWidgets('a short shelf has none', (tester) async {
      await _open(tester, mugs: 3);
      expect(find.text(Strings.colophonFin), findsNothing);
      expect(find.text(Strings.colophonEnd), findsNothing);
    });

    for (final size in UiSize.values) {
      testWidgets('fits at ${size.name} size', (tester) async {
        // At Compact the whole sample catalog fits a tall screen, so the
        // shelf is long only on a shorter one.
        await _open(
          tester,
          mugs: 12,
          size: size,
          height: size.factor < 1 ? 600 : 800,
        );
        await _toEnd(tester);
        expect(find.text(Strings.colophonFin), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('bookplate on the shelf', () {
    Future<TestGesture> pull(WidgetTester tester) async {
      final gesture = await tester.startGesture(const Offset(200, 500));
      await gesture.moveBy(const Offset(0, 30));
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 300));
      return gesture;
    }

    for (final size in UiSize.values) {
      testWidgets(
        'shows "Ex libris" with the count at ${size.name} size, clear '
        'of the Settings ribbon',
        (tester) async {
          await _open(tester, mugs: 12, size: size);
          expect(find.text(Strings.bookplateTitle), findsNothing);
          final gesture = await pull(tester);
          expect(find.text(Strings.bookplateTitle), findsOneWidget);
          expect(find.text(Strings.bookplateMugs(12)), findsOneWidget);
          final plate = tester.getRect(find.byType(Bookplate));
          expect(
            plate.overlaps(tester.getRect(find.byType(RibbonBookmark))),
            isFalse,
          );
          expect(plate.left, greaterThanOrEqualTo(0));
          expect(plate.right, lessThanOrEqualTo(400));
          await gesture.up();
          await tester.pumpAndSettle();
          expect(find.text(Strings.bookplateTitle), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('sign on Home', () {
    testWidgets('five taps turn it over, and the Settings ribbon still opens '
        'Settings', (tester) async {
      await _open(tester, mugs: 3);
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byType(SwingSign));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pump(SwingSign.flipTime);
      expect(find.text('coffee'), findsOneWidget);
      await tester.tap(find.byType(RibbonBookmark));
      await tester.pumpAndSettle();
      expect(find.text(Strings.settingsTitle), findsWidgets);
    });
  });
}
