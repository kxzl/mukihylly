// The sponsor eggs: signatures at the end of a long shelf, and stars from a
// name on the sponsors page. They celebrate; they unlock nothing.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_colophon.dart';
import 'package:mukihylly/ui/screens/thanks/sponsor_name.dart';

import '../../helpers/fake_catalog.dart';
import 'helpers.dart';

CollectionEntry _owned() =>
    CollectionEntry(mark: Mark.owned, added: DateTime(2026, 1, 1));

Future<void> _openShelfEnd(
  WidgetTester tester,
  List<String>? sponsors, {
  UiSize size = UiSize.normal,
}) async {
  // At Compact the whole sample catalog fits a tall screen, so the shelf is
  // long only on a shorter one.
  tester.view
    ..physicalSize = Size(400, size.factor < 1 ? 600 : 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final refresh = await refreshWithSponsors(tester, sponsors);
  final catalog = sampleCatalog();
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: catalog),
      refresh: refresh,
      collection: fakeCollection(
        entries: {for (final m in catalog.mugs) m.id: _owned()},
        settings: AppSettings(uiSize: size),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final position = tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position;
  position.jumpTo(position.maxScrollExtent);
  await tester.pumpAndSettle();
}

void main() {
  // The build with sponsoring, whatever the define says.
  setUp(() => AppConfig.debugSponsors = true);
  tearDown(() => AppConfig.debugSponsors = null);

  tearDown(() => ShelfColophon.now = DateTime.now);

  group('names for the day', () {
    final names = [for (var i = 0; i < 10; i++) 'Name $i'];

    test('a short list is shown whole', () {
      expect(ShelfColophon.namesFor(['A', 'B'], DateTime(2026, 12, 21)), [
        'A',
        'B',
      ]);
    });

    test('a long list shows six, and the start moves on one a day', () {
      final a = ShelfColophon.namesFor(names, DateTime(2026, 12, 21));
      final b = ShelfColophon.namesFor(names, DateTime(2026, 12, 22));
      expect(a, hasLength(ShelfColophon.maxNames));
      expect(b, hasLength(ShelfColophon.maxNames));
      expect(b.first, a[1]);
      expect(
        {
          for (var d = 0; d < 10; d++)
            ...ShelfColophon.namesFor(names, DateTime(2026, 12, 1 + d)),
        },
        containsAll(names),
        reason: 'every name comes round',
      );
    });
  });

  group('the end of a long shelf', () {
    testWidgets('with sponsors it thanks them by name', (tester) async {
      await _openShelfEnd(tester, ['Anna Berg', 'Bob']);
      expect(find.text(Strings.sponsorsThanksLine), findsOneWidget);
      expect(find.text('Anna Berg'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text(Strings.sponsorsNameHere), findsNothing);
    });

    testWidgets('with none it says your name could be here, and links', (
      tester,
    ) async {
      await _openShelfEnd(tester, null);
      expect(find.text(Strings.sponsorsNameHere), findsOneWidget);
      expect(find.text(Strings.sponsorsThanksLine), findsNothing);
      await tester.tap(find.byKey(const ValueKey('sponsors-invite')));
      await tester.pumpAndSettle();
      expect(find.text(Strings.sponsorsIntro), findsOneWidget);
    });

    for (final size in UiSize.values) {
      testWidgets('names fit at ${size.name} size', (tester) async {
        await _openShelfEnd(tester, [
          for (var i = 0; i < 8; i++) 'A fairly long sponsor name $i',
        ], size: size);
        expect(find.text(Strings.colophonFin), findsOneWidget);
        expect(find.text(Strings.sponsorsThanksLine), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the invitation fits at ${size.name} size', (tester) async {
        await _openShelfEnd(tester, null, size: size);
        expect(find.text(Strings.sponsorsNameHere), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the invitation unlocks and changes nothing', (tester) async {
      await _openShelfEnd(tester, null);
      await tester.tap(find.byKey(const ValueKey('sponsors-invite')));
      await tester.pumpAndSettle();
      expect(find.text(Strings.sponsorsUnlocks), findsOneWidget);
    });
  });

  group('stars from a sponsor name', () {
    Future<void> open(WidgetTester tester, {bool reduced = false}) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final refresh = await refreshWithSponsors(tester, ['Anna Berg', 'Bob']);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          refresh: refresh,
          collection: fakeCollection(
            settings: AppSettings(
              motion: reduced ? MotionSetting.reduced : MotionSetting.system,
            ),
          ),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.sponsors);
      await tester.pumpAndSettle();
    }

    Finder stars() => find.descendant(
      of: find.byType(SponsorName),
      matching: find.byType(PencilDoodle),
    );

    testWidgets('a tap on a name sends up a star that fades', (tester) async {
      await open(tester);
      expect(stars(), findsNothing);
      await tester.tap(find.text('Anna Berg'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(stars(), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(stars(), findsNothing);
    });

    testWidgets('reduced motion: the star fades in place', (tester) async {
      await open(tester, reduced: true);
      await tester.tap(find.text('Bob'));
      await tester.pump(const Duration(milliseconds: 40));
      final at = tester.getCenter(stars());
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getCenter(stars()), at);
      await tester.pump(const Duration(milliseconds: 200));
      expect(stars(), findsNothing);
    });
  });
}
