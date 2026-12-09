import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/missing/all_owned.dart';
import 'package:mukihylly/ui/screens/missing/missing_body.dart';

import '../../../helpers/fake_catalog.dart';
import '../../../helpers/fixture_catalog.dart';

Widget panel({Random? random, ThemeData? theme}) => MaterialApp(
  theme: theme ?? AppTheme.light,
  home: Scaffold(body: AllOwnedPanel(random: random)),
);

String shownQuote(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('all-owned-quote'))).data!;

Future<void> openMissing(
  WidgetTester tester,
  Map<String, CollectionEntry> entries,
) async {
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: fakeCollection(entries: entries),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(AppRoutes.missing);
  await tester.pumpAndSettle();
}

void main() {
  group('the quotes', () {
    test('there are three to five, all different and short', () {
      final quotes = Strings.allOwnedQuotes;
      expect(quotes.length, inInclusiveRange(3, 5));
      expect(quotes.toSet(), hasLength(quotes.length));
      for (final q in quotes) {
        expect(q.length, lessThan(160), reason: q);
      }
    });

    test('use no character names', () {
      final all = [
        Strings.allOwnedTitle,
        ...Strings.allOwnedQuotes,
      ].join(' ').toLowerCase();
      for (final banned in [
        'moomin',
        'muumi',
        'snufkin',
        'little my',
        'sniff',
        'snork',
        'hattifattener',
        'groke',
      ]) {
        expect(all, isNot(contains(banned)));
      }
    });
  });

  group('AllOwnedPanel', () {
    testWidgets('shows the title, the art, a quote and the plain line', (
      tester,
    ) async {
      await tester.pumpWidget(panel());
      await tester.pumpAndSettle();
      expect(find.text(Strings.allOwnedTitle), findsOneWidget);
      expect(find.text(Strings.allOwned), findsOneWidget);
      expect(find.byKey(const ValueKey('all-owned-art')), findsOneWidget);
      // Over a scene the text sits on a kit card.
      expect(find.byType(PencilCard), findsOneWidget);
      expect(Strings.allOwnedQuotes, contains(shownQuote(tester)));
    });

    testWidgets('a seeded random picks the matching quote', (tester) async {
      await tester.pumpWidget(panel(random: Random(7)));
      await tester.pumpAndSettle();
      expect(
        shownQuote(tester),
        Strings.allOwnedQuotes[Random(7)
            .nextInt(Strings.allOwnedQuotes.length)],
      );
    });

    testWidgets('different seeds reach more than one quote', (tester) async {
      final seen = <String>{};
      for (var seed = 0; seed < 20; seed++) {
        await tester.pumpWidget(panel(random: Random(seed)));
        await tester.pumpAndSettle();
        seen.add(shownQuote(tester));
        await tester.pumpWidget(const SizedBox());
      }
      expect(seen.length, greaterThan(1));
    });

    testWidgets('keeps its quote when the page rebuilds', (tester) async {
      await tester.pumpWidget(panel());
      await tester.pumpAndSettle();
      final first = shownQuote(tester);
      for (var i = 0; i < 5; i++) {
        await tester.pumpWidget(panel());
        await tester.pump();
        expect(shownQuote(tester), first);
      }
    });

    testWidgets('paints in the dark theme too, and fits a 360 dp screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(panel(theme: AppTheme.dark));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final art = tester.getRect(find.byKey(const ValueKey('all-owned-art')));
      expect(art.left, greaterThanOrEqualTo(0));
      expect(art.right, lessThanOrEqualTo(360));
    });

    testWidgets('the art is a cut-paper mug under the stars doodle', (
      tester,
    ) async {
      await tester.pumpWidget(panel());
      await tester.pumpAndSettle();
      final art = find.byKey(const ValueKey('all-owned-art'));
      expect(
        find.descendant(of: art, matching: find.byType(PencilMug)),
        findsOneWidget,
      );
      final stars = find.descendant(
        of: art,
        matching: find.byType(PencilDoodle),
      );
      expect(stars, findsOneWidget);
      expect(find.byType(PencilDoodle), findsOneWidget);
      // The stars float above the mug and the title, not over them.
      expect(
        tester.getRect(stars).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byType(PencilMug)).top +
              PencilTokens.starsSize.height,
        ),
      );
      expect(
        tester.getRect(stars).bottom,
        lessThanOrEqualTo(tester.getRect(find.text(Strings.allOwnedTitle)).top),
      );
    });

    testWidgets('the art is hidden from a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(panel());
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ExcludeSemantics),
          matching: find.byKey(const ValueKey('all-owned-art')),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  testWidgets('Not yet owned shows the panel when every mug is owned', (
    tester,
  ) async {
    await openMissing(tester, {
      for (final m in fixtureCatalog().mugs)
        m.id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
    });

    expect(find.byType(AllOwnedPanel), findsOneWidget);
    expect(find.text(Strings.allOwnedTitle), findsOneWidget);
    expect(find.text(Strings.allOwned), findsOneWidget);
    expect(Strings.allOwnedQuotes, contains(shownQuote(tester)));
    // No list, search or chips under the egg.
    expect(
      find.descendant(
        of: find.byType(MissingBody),
        matching: find.byType(PencilChip),
      ),
      findsNothing,
    );
  });

  testWidgets('a wishlist mug is not owned, so no panel', (tester) async {
    await openMissing(tester, {
      for (final m in fixtureCatalog().mugs)
        m.id: CollectionEntry(
          mark: m.id == 'alpha' ? Mark.wishlist : Mark.owned,
          added: DateTime(2026, 12, 1),
        ),
    });
    expect(find.byType(AllOwnedPanel), findsNothing);
    expect(find.text('Alpha Mug'), findsOneWidget);
  });
}
