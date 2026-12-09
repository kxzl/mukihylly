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
import 'package:mukihylly/ui/screens/overview/overview_counts.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';
import 'package:mukihylly/ui/screens/overview/overview_worth.dart';
import 'package:mukihylly/ui/widgets/mug_picture.dart';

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

  testWidgets('the worth is one lamp note, the counts one ruled card', (
    tester,
  ) async {
    await pump(tester);
    // One note (the worth), no stat tiles.
    final notes = find.byType(PencilNote);
    expect(notes, findsOneWidget);
    expect(tester.widget<PencilNote>(notes).tint, PencilTint.lamp);
    expect(
      find.descendant(of: notes, matching: find.text(Strings.overviewWorth)),
      findsOneWidget,
    );
    // The counts: five lines in one paper card, each a button of its own.
    final counts = find.byType(OverviewCounts);
    expect(counts, findsOneWidget);
    final lines = find.descendant(
      of: counts,
      matching: find.byType(PencilPressable),
    );
    expect(lines, findsNWidgets(5));
    expect(
      find.descendant(of: counts, matching: find.byType(PencilCard)),
      findsOneWidget,
    );
    final handle = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        RegExp('^${RegExp.escape(Strings.overviewOwned)}, 2\$'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('a series is a small plank of mugs, owned filled and missing '
      'as outlines', (tester) async {
    await pump(tester);
    final catalog = sampleCatalog();
    final row = find.byType(SeriesRow).first;
    final progress = tester.widget<SeriesRow>(row).progress;
    final mugs = find.descendant(of: row, matching: find.byType(PencilMug));
    expect(mugs, findsNWidgets(progress.total));
    final colors = tester
        .widgetList<PencilMug>(mugs)
        .map((m) => m.color)
        .toList();
    final filled = colors.where((c) => c.a > 0).length;
    expect(filled, progress.owned);
    // The mugs wear the colour they have on the shelf.
    final series = catalog.mugs.firstWhere((m) => m.series == progress.name);
    expect(progress.slot, MugPicture.seriesSlot(series));
    expect(find.byType(PencilPlank), findsAtLeastNWidgets(1));
    // Shape and pattern are the shelf's: from the mug's place in its series.
    final looks = tester
        .widgetList<PencilMug>(mugs)
        .map((m) => (m.shape, m.pattern))
        .toList();
    expect(looks, [
      for (final m in progress.mugs)
        (
          MugPicture.shapeOf(m.mug, catalog),
          MugPicture.patternOf(m.mug, catalog),
        ),
    ]);
  });

  testWidgets('an empty collection draws every mug as an outline and shows '
      'no fine print', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: fakeCollection(),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(AppRoutes.overview);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final mugs = tester.widgetList<PencilMug>(find.byType(PencilMug));
    expect(mugs, isNotEmpty);
    expect(mugs.every((m) => m.color.a == 0), isTrue);
    expect(find.text(Strings.overviewNote), findsNothing);
    expect(find.textContaining('from the rough guide'), findsNothing);
  });

  testWidgets('the fine print is drawn once, inside the lamp note', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text(Strings.overviewNote), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(OverviewWorth),
        matching: find.text(Strings.overviewNote),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'the mini planks cache their pictures: no new picture on rebuild',
    (tester) async {
      PencilPictureCache.clear();
      await pump(tester);
      final misses = PencilPictureCache.misses;
      // Scrolling or rebuilding the page records nothing again.
      await tester.pumpAndSettle();
      expect(PencilPictureCache.misses, misses);
    },
  );

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('fits at text scale 2 in $language', (tester) async {
      await pump(tester, language: language, textScale: 2);
      expect(tester.takeException(), isNull);
      // The five count lines stand one under the other, inside the card.
      final lines = find.descendant(
        of: find.byType(OverviewCounts),
        matching: find.byType(PencilPressable),
      );
      final tops = {
        for (final e in lines.evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      };
      expect(tops.length, 5);
      final card = find.descendant(
        of: find.byType(OverviewCounts),
        matching: find.byType(PencilCard),
      );
      for (final e in lines.evaluate()) {
        expect(
          tester.getRect(find.byWidget(e.widget)).right,
          lessThanOrEqualTo(tester.getRect(card).right),
        );
      }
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
