// The round 5 kit pieces (art pass 3): the chip's selected tint (finding
// 7), the eight note doodles (finding 9), the stripe pattern of the mug
// (finding 3) and kit gallery page 1 as the app ships it (finding 14).
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';

import '../../helpers/bundled_fonts.dart';
import 'kit_helpers.dart';

Future<void> _pump(WidgetTester tester, Widget child, {bool dark = false}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(body: Center(child: child)),
      ),
    );

PillPainter _pill(WidgetTester tester, String label) => tester
    .widgetList<CustomPaint>(
      find.descendant(
        of: find.widgetWithText(PencilChip, label),
        matching: find.byType(CustomPaint),
      ),
    )
    .map((p) => p.painter)
    .whereType<PillPainter>()
    .single;

void main() {
  setUpAll(loadBundledFonts);

  group('PencilChip.selectedTint', () {
    testWidgets('a selected chip takes the tint it is given, lavender by '
        'default; an unselected chip takes none', (tester) async {
      final c = PencilStyle.light.colors;
      await _pump(
        tester,
        Row(
          children: [
            PencilChip(label: 'A', selected: true, onSelected: (_) {}),
            PencilChip(
              label: 'B',
              selected: true,
              selectedTint: c.spruce,
              onSelected: (_) {},
            ),
            PencilChip(
              label: 'C',
              selected: false,
              selectedTint: c.spruce,
              onSelected: (_) {},
            ),
          ],
        ),
      );
      expect(_pill(tester, 'A').accent, c.lavender);
      expect(_pill(tester, 'B').accent, c.spruce);
      expect(_pill(tester, 'C').accent, isNull);
    });
  });

  group('note doodles', () {
    test('a kind that is not a note doodle is refused', () {
      expect(
        () => PencilDoodle.note(PencilDoodleKind.steam),
        throwsAssertionError,
      );
    });

    test('eight, one per settings note, none of the older three', () {
      expect(PencilDoodleKind.notes, hasLength(8));
      expect(PencilDoodleKind.notes.toSet(), hasLength(8));
      for (final old in [
        PencilDoodleKind.steam,
        PencilDoodleKind.stars,
        PencilDoodleKind.sleepyFace,
      ]) {
        expect(PencilDoodleKind.notes, isNot(contains(old)));
      }
    });

    for (final dark in [false, true]) {
      testWidgets('each draws at the note size, takes no semantics and is a '
          'cached picture, ${dark ? 'dark' : 'light'}', (tester) async {
        await _pump(
          tester,
          Wrap(
            children: [
              for (final kind in PencilDoodleKind.notes)
                PencilDoodle.note(kind, key: ValueKey(kind)),
            ],
          ),
          dark: dark,
        );
        expect(tester.takeException(), isNull);
        final style = dark ? PencilStyle.dark : PencilStyle.light;
        final keys = <Object>{};
        for (final kind in PencilDoodleKind.notes) {
          final doodle = find.byKey(ValueKey(kind));
          expect(
            tester.getSize(doodle),
            PencilTokens.noteDoodleSize,
            reason: '$kind',
          );
          final painter =
              tester
                      .widget<CustomPaint>(
                        find.descendant(
                          of: doodle,
                          matching: find.byType(CustomPaint),
                        ),
                      )
                      .painter!
                  as DoodlePainter;
          expect(painter.kind, kind);
          expect(identical(painter.style, style), isTrue);
          keys.add(painter.cacheKey);
        }
        expect(keys, hasLength(8), reason: 'one picture per doodle');
        expect(
          find.descendant(
            of: find.byType(PencilDoodle),
            matching: find.byType(ExcludeSemantics),
          ),
          findsNWidgets(8),
        );
      });
    }
  });

  test('the stripe is a fourth pattern, cached apart from the others', () {
    expect(PencilMugPattern.values, [
      PencilMugPattern.plain,
      PencilMugPattern.band,
      PencilMugPattern.dots,
      PencilMugPattern.stripe,
    ]);
    final c = PencilStyle.light.colors;
    final keys = {
      for (final pattern in PencilMugPattern.values)
        MugPainter(
          PencilStyle.light,
          shape: PencilMugShape.belly,
          color: c.cottage,
          pattern: pattern,
          patternColor: c.lamp,
        ).cacheKey,
    };
    expect(keys, hasLength(4));
  });

  testWidgets('gallery page 1 shows what ships: three tabs in English, the '
      'app sign, the gear sticker, the search field', (tester) async {
    await pumpGallery(tester, dark: false);
    final strip = tester.widget<PencilNavStrip>(find.byType(PencilNavStrip));
    expect(strip.items.map((i) => i.label), [
      Strings.tabShelf,
      Strings.tabMissing,
      Strings.navOverview,
    ]);
    expect(
      tester.widget<PencilSignTitle>(find.byType(PencilSignTitle)).text,
      Strings.appName,
    );
    final stickers = tester
        .widgetList<PencilStickerButton>(find.byType(PencilStickerButton))
        .where((s) => s.glyph == PencilGlyph.settings);
    expect(stickers, hasLength(1));
    expect(find.text(Strings.searchHint), findsOneWidget);
    expect(find.byType(PencilDoodle), findsNWidgets(8));
  });
}
