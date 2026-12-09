// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';
import 'package:mukihylly/ui/screens/overview_screen.dart';
import 'package:mukihylly/ui/screens/overview/series_bar.dart';

import '../../../helpers/bundled_fonts.dart';
import '../../../helpers/fake_catalog.dart';

Future<void> pump(
  WidgetTester tester, {
  String language = 'en',
  double textScale = 1,
  Size size = const Size(360, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final catalog = sampleCatalog();
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: catalog),
      collection: fakeCollection(
        settings: AppSettings(language: language),
        entries: {
          for (final mug in catalog.mugs.take(2))
            mug.id: CollectionEntry(
              mark: Mark.owned,
              added: DateTime(2026, 12, 1),
              value: 123456,
            ),
        },
      ),
    ),
  );
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushReplacementNamed(AppRoutes.overview);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);
  tearDown(() => L10n.setLanguage('en'));

  testWidgets('tiles and series are pencil cards with one label each', (
    tester,
  ) async {
    await pump(tester);
    final series = sampleCatalog().mugs.map((m) => m.series).toSet().length;
    // Six tiles plus one card per series (rows build lazily: at least the
    // first fits on a tall phone).
    expect(find.byType(PencilCard), findsAtLeastNWidgets(7));
    // The bars are the series progress only: the tiles carry no swatch.
    expect(find.byType(PencilBar), findsAtLeastNWidgets(1));
    expect(
      find.descendant(
        of: find.byType(NumberTile),
        matching: find.byType(PencilBar),
      ),
      findsNothing,
    );
    expect(series, greaterThan(0));
    final handle = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        RegExp('^${RegExp.escape(Strings.overviewOwned)}\\n2\$'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('the six stat tiles are tinted cards in the four note tints', (
    tester,
  ) async {
    await pump(tester);
    final tiles = find.byType(NumberTile);
    expect(tiles, findsNWidgets(6));
    final tints = {
      for (final e in tiles.evaluate())
        find
            .descendant(
              of: find.byWidget(e.widget),
              matching: find.byType(PencilCard),
            )
            .evaluate()
            .map((c) => (c.widget as PencilCard).tint)
            .single,
    };
    expect(tints, {
      PencilTint.lamp,
      PencilTint.lavender,
      PencilTint.spruce,
      PencilTint.heart,
    });
    // The series cards stay paper.
    final plain = find.byWidgetPredicate(
      (w) => w is PencilCard && w.tint == null,
    );
    expect(plain, findsAtLeastNWidgets(1));
  });

  testWidgets('the fine print is drawn once, inside the lamp note', (
    tester,
  ) async {
    await pump(tester);
    for (final line in [Strings.overviewNote]) {
      expect(find.text(line), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(OverviewNotes),
          matching: find.text(line),
        ),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: find.byType(OverviewTiles),
        matching: find.text(Strings.overviewNote),
      ),
      findsNothing,
    );
  });

  testWidgets('the bar caches one picture per colour and percent', (
    tester,
  ) async {
    PencilPictureCache.clear();
    await pump(tester);
    final misses = PencilPictureCache.misses;
    // Scrolling or rebuilding the page records nothing again.
    await tester.pumpAndSettle();
    expect(PencilPictureCache.misses, misses);
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('fits at text scale 2 in $language', (tester) async {
      await pump(tester, language: language, textScale: 2);
      expect(tester.takeException(), isNull);
      // At large text the tiles stand in one column: no two share a row.
      final tops = {
        for (final e in find.byType(NumberTile).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      };
      expect(tops.length, 6);
      // The series title keeps its tag inside the page and stays a header.
      final title = find.byType(PencilSectionTitle);
      await tester.scrollUntilVisible(title, 300);
      expect(title, findsOneWidget);
      final tag = find.descendant(
        of: title,
        matching: find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is TagPainter,
        ),
      );
      expect(tester.getSize(tag).width, lessThanOrEqualTo(360));
      expect(
        tester.getRect(tag).right,
        lessThanOrEqualTo(tester.getSize(find.byType(MaterialApp)).width),
      );
    });
  }
}
