// The late night page: the sleeping cat on every page change and one slip.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/screens/shelf/home_gags.dart';
import 'package:mukihylly/ui/widgets/late_night_host.dart';

import '../../helpers/fake_catalog.dart';

void main() {
  tearDown(() {
    BookGag.now = DateTime.now;
    BookGag.enabled = null;
    LateNightHost.enabled = null;
    LateNightHost.reset();
  });

  group('late night hours', () {
    test('01:00 to 04:59 are late; the rest of the day is not', () {
      expect(BookGag.isLateNight(DateTime(2026, 12, 20, 0, 59)), isFalse);
      expect(BookGag.isLateNight(DateTime(2026, 12, 20, 1)), isTrue);
      expect(BookGag.isLateNight(DateTime(2026, 12, 20, 4, 59)), isTrue);
      expect(BookGag.isLateNight(DateTime(2026, 12, 20, 5)), isFalse);
      expect(BookGag.isLateNight(DateTime(2026, 12, 20, 14)), isFalse);
    });

    test('late at night every change shows the cat, never the bird', () {
      BookGag.enabled = true;
      BookGag.now = () => DateTime(2026, 12, 20, 2, 30);
      const spots = [HomeGags.shelfBird, HomeGags.shelfCat];
      for (var turn = 1; turn <= 40; turn++) {
        expect(BookGag.pick('shelf', turn, spots), HomeGags.shelfCat);
      }
      // A page with no cat spot picks as by day: not every change.
      final picks = [
        for (var t = 1; t <= 30; t++)
          BookGag.pick('missing', t, const [HomeGags.missingHeart]),
      ];
      expect(picks.contains(null), isTrue);
    });

    test('by day it is the old random pick, one change in three', () {
      BookGag.enabled = true;
      BookGag.now = () => DateTime(2026, 12, 20, 14);
      const spots = [HomeGags.shelfBird, HomeGags.shelfCat];
      final picks = [
        for (var turn = 1; turn <= 90; turn++)
          BookGag.pick('shelf', turn, spots),
      ];
      expect(picks.where((p) => p == null).length, greaterThan(40));
      expect(picks.where((p) => p == HomeGags.shelfBird), isNotEmpty);
    });
  });

  group('the slip', () {
    Future<void> open(WidgetTester tester, DateTime now) async {
      LateNightHost.enabled = true;
      BookGag.now = () => now;
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(),
        ),
      );
      await tester.pump(
        LateNightHost.delay + const Duration(milliseconds: 100),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> drain(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 3));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('opened at 02:30 it says the mugs will keep, once', (
      tester,
    ) async {
      await open(tester, DateTime(2026, 12, 20, 2, 30));
      expect(find.text(Strings.lateNight), findsOneWidget);
      await drain(tester);
      expect(find.text(Strings.lateNight), findsNothing);
      // Home opened again in the same run: not again.
      await tester.pumpWidget(const SizedBox());
      await open(tester, DateTime(2026, 12, 20, 2, 40));
      expect(find.text(Strings.lateNight), findsNothing);
      await drain(tester);
    });

    for (final hour in [0, 5, 14, 23]) {
      testWidgets('opened at $hour:00 there is no slip', (tester) async {
        await open(tester, DateTime(2026, 12, 20, hour));
        expect(find.text(Strings.lateNight), findsNothing);
        await drain(tester);
      });
    }

    testWidgets('with large text there is no slip over the mugs', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, DateTime(2026, 12, 20, 2, 30));
      expect(find.text(Strings.lateNight), findsNothing);
      await drain(tester);
    });

    testWidgets('it says nothing about sleep or health', (tester) async {
      expect(Strings.lateNight.toLowerCase(), isNot(contains('sleep')));
      expect(Strings.lateNight.toLowerCase(), isNot(contains('bed')));
    });
  });
}
