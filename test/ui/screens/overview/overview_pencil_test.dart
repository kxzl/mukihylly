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
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/overview_counts.dart';
import 'package:mukihylly/ui/screens/overview/overview_tiles.dart';
import 'package:mukihylly/ui/screens/overview/price_tag.dart';
import 'package:mukihylly/ui/screens/overview/printed.dart';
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

  testWidgets('the worth is printed with a standing price tag, the counts '
      'are a ruled table', (tester) async {
    await pump(tester);
    // No card and no note: the page is printed flat.
    expect(find.byType(PencilNote), findsNothing);
    expect(find.byType(PencilCard), findsNothing);
    final worth = find.byType(OverviewWorth);
    expect(worth, findsOneWidget);
    expect(
      find.descendant(of: worth, matching: find.text(Strings.overviewWorth)),
      findsOneWidget,
    );
    // The tag stands (a StandUp); text never stands up, so none is inside
    // any standing piece of the page.
    expect(
      find.ancestor(
        of: find.byType(OverviewPriceTag),
        matching: find.byType(StandUp),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(StandUp), matching: find.byType(Text)),
      findsNothing,
    );
    // The counts: five lines, each a button of its own, between six rules.
    final counts = find.byType(OverviewCounts);
    expect(counts, findsOneWidget);
    final lines = find.descendant(
      of: counts,
      matching: find.byType(PencilPressable),
    );
    expect(lines, findsNWidgets(5));
    expect(
      find.descendant(of: counts, matching: find.byType(PrintedRule)),
      findsNWidgets(6),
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

  testWidgets('the price tag hangs from a string that reaches its hole', (
    tester,
  ) async {
    await pump(tester);
    final tag = DetailBookTokens.priceTag;
    final hung = find.byType(HungPriceTag);
    expect(hung, findsOneWidget);
    expect(
      tester.getSize(hung),
      Size(tag.width, tag.height + HungPriceTag.string),
    );
    // It hinges at its top, on the string.
    expect(
      tester
          .widget<StandUp>(
            find.descendant(of: hung, matching: find.byType(StandUp)),
          )
          .hinge,
      Alignment.topCenter,
    );
    // The knot is on the tag's punched hole.
    final tagTop = tester.getTopLeft(find.byType(OverviewPriceTag)).dy;
    final holeY =
        tagTop -
        tester.getTopLeft(hung).dy +
        tag.height * OverviewPriceTag.holeAt;
    final string = tester
        .widgetList<CustomPaint>(
          find.descendant(of: hung, matching: find.byType(CustomPaint)),
        )
        .map((p) => p.painter)
        .whereType<HungStringPainter>()
        .single;
    expect(string.holeY, closeTo(holeY, 0.01));
    // Nothing of it is read out.
    expect(
      find.descendant(of: hung, matching: find.byType(ExcludeSemantics)),
      findsWidgets,
    );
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
    // The step and its mugs stand up together; the name and count are
    // printed over them.
    expect(
      find.descendant(of: row, matching: find.byType(StandUp)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text(progress.name)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row,
        matching: find.text(
          Strings.overviewSeriesCount(progress.owned, progress.total),
        ),
      ),
      findsOneWidget,
    );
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

  testWidgets('the fine print is drawn once, under the printed worth', (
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
      // The five count lines stand one under the other, inside the page.
      final lines = find.descendant(
        of: find.byType(OverviewCounts),
        matching: find.byType(PencilPressable),
      );
      final tops = {
        for (final e in lines.evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      };
      expect(tops.length, 5);
      final page = tester.getRect(find.byType(OverviewCounts));
      for (final e in lines.evaluate()) {
        final line = tester.getRect(find.byWidget(e.widget));
        expect(line.right, lessThanOrEqualTo(page.right));
        expect(line.left, greaterThanOrEqualTo(page.left));
      }
      // The series heading stays a header and inside the page.
      final title = find.text(Strings.overviewSeries);
      await tester.scrollUntilVisible(title, 300);
      expect(title, findsOneWidget);
      expect(
        tester.getRect(title).right,
        lessThanOrEqualTo(tester.getSize(find.byType(MaterialApp)).width),
      );
    });
  }
}
