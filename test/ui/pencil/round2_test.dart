// The round 2 kit pieces (art pass, WP1): a leading glyph on buttons and
// chips, the plain and two-line tag, the note and the confirm dialog, the
// tinted card, the photo plate, the radio mark, doodles, the section title,
// one pencil lift per piece, the night plank and the mug glyph's colours.
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/icons/pencil_types.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_line.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';

import '../../helpers/bundled_fonts.dart';
import 'kit_helpers.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool dark = false,
  double scale = 1,
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: c!,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

/// A canvas that keeps the paths it is asked to draw.
class _PathSpy implements Canvas {
  final paths = <Path>[];

  @override
  void drawPath(Path path, Paint paint) => paths.add(path);

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  setUpAll(loadBundledFonts);

  group('leading glyph', () {
    testWidgets('a button with a heart says its label and keeps 44 dp', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        PencilButton(
          label: 'Wishlist',
          primary: false,
          glyph: PencilGlyph.wishlistOutline,
          onPressed: () {},
        ),
      );
      expect(find.byType(PencilIcon), findsOneWidget);
      expect(find.bySemanticsLabel('Wishlist'), findsOneWidget);
      expect(
        tester.getSize(find.byType(PencilButton)).height,
        greaterThanOrEqualTo(44),
      );
      handle.dispose();
    });

    testWidgets('on a chip the glyph replaces the tick, selected or not', (
      tester,
    ) async {
      for (final selected in [false, true]) {
        await _pump(
          tester,
          PencilChip(
            label: 'Wishlist',
            selected: selected,
            glyph: selected
                ? PencilGlyph.wishlistFilled
                : PencilGlyph.wishlistOutline,
            onSelected: (_) {},
          ),
        );
        expect(find.byType(PencilIcon), findsOneWidget);
        final ticks = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((p) => p.painter is TickPainter);
        expect(ticks, isEmpty, reason: 'selected: $selected');
      }
      // Without a glyph the selected chip keeps its tick.
      await _pump(
        tester,
        PencilChip(label: 'All', selected: true, onSelected: (_) {}),
      );
      expect(
        tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((p) => p.painter is TickPainter),
        hasLength(1),
      );
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('glyph button and chip do not overflow at text scale '
          '$scale', (tester) async {
        await _pump(
          tester,
          SizedBox(
            width: 240,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PencilButton(
                  label: 'Ønskeliste og mer',
                  primary: false,
                  glyph: PencilGlyph.wishlistFilled,
                  onPressed: () {},
                ),
                PencilChip(
                  label: 'Ønskeliste',
                  selected: true,
                  glyph: PencilGlyph.wishlistFilled,
                  onSelected: (_) {},
                ),
              ],
            ),
          ),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('tags', () {
    testWidgets('a plain tag has no string and no hole', (tester) async {
      await _pump(tester, const PencilTag(label: '7 mugs', hanging: false));
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byType(PencilTag),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as TagPainter;
      expect(painter.hanging, isFalse);
      final spy = _PathSpy();
      painter.draw(spy, const Size(80, 34));
      // Paper, grain clip, outline: no hole ring, no string ribbon above.
      for (final p in spy.paths) {
        expect(p.getBounds().top, greaterThanOrEqualTo(0.5));
      }
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('a long name wraps to two lines at one size and the tag '
          'grows (scale $scale)', (tester) async {
        const name = 'Kettle on the Stove';
        await _pump(
          tester,
          SizedBox(
            // The shelf's card width, and the wider room large text gets.
            width: scale == 1 ? 104 : 200,
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PencilTag(label: 'Rose', maxLines: 2),
                PencilTag(label: name, maxLines: 2),
              ],
            ),
          ),
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        final short = tester.renderObject<RenderParagraph>(find.text('Rose'));
        final long = tester.renderObject<RenderParagraph>(find.text(name));
        expect(long.text.style!.fontSize, short.text.style!.fontSize);
        expect(long.didExceedMaxLines, isFalse);
        expect(
          tester.getSize(find.text(name)).height,
          greaterThan(tester.getSize(find.text('Rose')).height * 1.5),
        );
        expect(
          tester.getSize(find.byType(PencilTag).last).height,
          greaterThan(tester.getSize(find.byType(PencilTag).first).height),
        );
        expect(
          tester.getSize(find.byType(PencilTag).last).width,
          lessThanOrEqualTo(scale == 1 ? 104 : 200),
        );
      });
    }

    testWidgets('an ellipsis shows only after line two', (tester) async {
      const name = 'Little Lighthouse on the Far Northern Shore of the Sea';
      await _pump(
        tester,
        const SizedBox(width: 104, child: PencilTag(label: name, maxLines: 2)),
      );
      final p = tester.renderObject<RenderParagraph>(find.text(name));
      expect(p.didExceedMaxLines, isTrue);
      expect(p.maxLines, 2);
      expect(p.overflow, TextOverflow.ellipsis);
    });
  });

  group('note and confirm', () {
    for (final dark in [false, true]) {
      testWidgets('showPencilConfirm is a note: true on confirm, false on '
          'cancel and outside (${dark ? 'dark' : 'light'})', (tester) async {
        final handle = tester.ensureSemantics();
        final results = <bool>[];
        await _pump(
          tester,
          Builder(
            builder: (context) => PencilButton(
              label: 'Ask',
              onPressed: () async => results.add(
                await showPencilConfirm(
                  context,
                  title: 'Remove your photo?',
                  message: 'The catalog picture comes back.',
                  confirmLabel: 'Remove',
                  cancelLabel: 'Cancel',
                ),
              ),
            ),
          ),
          dark: dark,
        );
        for (final tap in ['Remove', 'Cancel', null]) {
          await tester.tap(find.text('Ask'));
          await tester.pumpAndSettle();
          expect(find.byType(PencilNote), findsOneWidget);
          expect(find.byType(AlertDialog), findsNothing);
          final note = tester
              .widgetList<CustomPaint>(find.byType(CustomPaint))
              .map((p) => p.painter)
              .whereType<NotePainter>()
              .single;
          final colors = dark ? AppColors.dark : AppColors.light;
          expect(note.paper, colors.noteLamp);
          for (final b in ['Remove', 'Cancel']) {
            final size = tester.getSize(find.widgetWithText(PencilButton, b));
            expect(size.height, greaterThanOrEqualTo(44));
          }
          final title = tester.getSemantics(find.text('Remove your photo?'));
          expect(title.flagsCollection.isHeader, isTrue);
          if (tap == null) {
            await tester.tapAt(const Offset(4, 4));
          } else {
            await tester.tap(find.text(tap));
          }
          await tester.pumpAndSettle();
          expect(find.byType(PencilNote), findsNothing);
        }
        expect(results, [true, false, false]);
        handle.dispose();
      });
    }

    testWidgets('the dialog holds at text scale 2.0 on a small phone', (
      tester,
    ) async {
      await _pump(
        tester,
        Builder(
          builder: (context) => PencilButton(
            label: 'Ask',
            onPressed: () => showPencilConfirm(
              context,
              title: 'Erstatte samlingen din?',
              message:
                  'Dette erstatter samlingen og bildene dine på denne '
                  'telefonen.',
              confirmLabel: 'Erstatt',
              cancelLabel: 'Avbryt',
            ),
          ),
        ),
        scale: 2,
        width: 320,
      );
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final note = tester.getRect(find.byType(PencilNote));
      expect(note.left, greaterThanOrEqualTo(0));
      expect(note.right, lessThanOrEqualTo(320));
    });

    Widget asker(void Function(bool) done, {Widget? content}) => Builder(
      builder: (context) => PencilButton(
        label: 'Ask',
        onPressed: () async {
          if (content == null) {
            done(
              await showPencilConfirm(
                context,
                title: 'Remove your photo?',
                confirmLabel: 'Remove',
                cancelLabel: 'Cancel',
              ),
            );
            return;
          }
          await showPencilDialog<void>(
            context,
            builder: (context) =>
                PencilNoteDialog(title: 'Name', content: content),
          );
        },
      ),
    );

    testWidgets('system Back closes the note with false, and Tab stays on '
        'its two buttons', (tester) async {
      final results = <bool>[];
      await _pump(tester, asker(results.add));
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      final seen = <String?>{};
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        seen.add(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<PencilButton>()
              ?.label,
        );
      }
      expect(seen, {'Remove', 'Cancel'});
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PencilNote), findsNothing);
      expect(results, [false]);
    });

    testWidgets('a note with a field stays above the keyboard', (tester) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await _pump(tester, asker((_) {}, content: const TextField()));
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(PencilNote)).bottom, lessThan(500));
      expect(tester.getRect(find.byType(TextField)).bottom, lessThan(500));
    });

    testWidgets('the note plays from a snapshot while it moves, live at rest', (
      tester,
    ) async {
      await _pump(tester, asker((_) {}));
      await tester.tap(find.text('Ask'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      SnapshotController controller() => tester
          .widget<SnapshotWidget>(
            // The snapshot sits round the note inside the dialog: the flap
            // hangs on the note's own top edge.
            find.descendant(
              of: find.byType(PencilNoteDialog),
              matching: find.byType(SnapshotWidget),
            ),
          )
          .controller;
      expect(controller().allowSnapshotting, isTrue);
      await tester.pumpAndSettle();
      expect(controller().allowSnapshotting, isFalse);
    });

    testWidgets('only the dialog paper tilts, 0.3 to 0.6 degrees; its text '
        'and buttons stand straight', (tester) async {
      await _pump(tester, asker((_) {}));
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      final turns = tester
          .widgetList<Transform>(
            find.descendant(
              of: find.byType(PencilNote),
              matching: find.byType(Transform),
            ),
          )
          .where((t) => t.transform.getRotation().entry(1, 0) != 0)
          .toList();
      expect(turns, hasLength(1));
      final degrees =
          math.asin(turns.single.transform.getRotation().entry(1, 0)).abs() *
          180 /
          math.pi;
      expect(degrees, inInclusiveRange(0.3, 0.6));
      expect(
        find.descendant(
          of: find.byWidget(turns.single),
          matching: find.byType(Text),
        ),
        findsNothing,
      );
    });

    testWidgets('a note takes the theme tint and the note ink', (tester) async {
      await _pump(
        tester,
        const PencilNote(tint: PencilTint.spruce, child: Text('Hi')),
        dark: true,
      );
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byType(PencilNote),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as NotePainter;
      expect(painter.paper, AppColors.dark.noteSpruce);
      final text = tester.renderObject<RenderParagraph>(find.text('Hi'));
      expect(text.text.style!.color, AppColors.dark.noteInk);
    });
  });

  testWidgets('a tinted card fills with the note tint, light and dark', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      await _pump(
        tester,
        const PencilCard(tint: PencilTint.heart, child: Text('2')),
        dark: dark,
      );
      await tester.pumpAndSettle();
      final p = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<CardPainter>()
          .single;
      expect(
        p.tint,
        dark ? AppColors.dark.noteHeart : AppColors.light.noteHeart,
      );
    }
  });

  testWidgets('radio mark and doodles are decoration, section title a '
      'header', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PencilSectionTitle('By series'),
          PencilRadioMark(selected: true),
          PencilDoodle.steam(),
          PencilDoodle.stars(),
          PencilDoodle.sleepyMug(),
        ],
      ),
    );
    final title = tester.getSemantics(find.text('By series'));
    expect(title.flagsCollection.isHeader, isTrue);
    final style = tester.widget<Text>(find.text('By series')).style!;
    expect(style.fontSize, AppTextSizes.section);
    expect(style.fontFamily, AppFonts.hand);
    expect(
      tester.getSize(find.byType(PencilDoodle).last),
      PencilTokens.sleepyMugSize,
    );
    // Nothing but the title reaches a screen reader.
    expect(tester.getSemantics(find.byType(PencilRadioMark)).label, isEmpty);
    handle.dispose();
  });

  testWidgets('three doodles record once and then only replay', (tester) async {
    PencilPictureCache.clear();
    Widget page() => const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PencilDoodle.steam(),
        PencilDoodle.stars(),
        PencilDoodle.sleepyMug(),
        PencilDoodle.steam(),
      ],
    );
    await _pump(tester, page());
    final cold = PencilPictureCache.misses;
    // Steam (twice, one picture), stars, the sleepy face and its mug.
    expect(cold, 4);
    await _pump(tester, SizedBox(width: 400, child: page()));
    for (final ro in tester.allRenderObjects) {
      if (ro is RenderCustomPaint) ro.markNeedsPaint();
    }
    await tester.pump();
    expect(PencilPictureCache.misses, cold);
  });

  testWidgets('a row of 40 photo plates and notes shares a few pictures', (
    tester,
  ) async {
    PencilPictureCache.clear();
    await _pump(
      tester,
      SingleChildScrollView(
        child: Wrap(
          children: [
            for (var i = 0; i < 40; i++)
              SizedBox(
                width: 56,
                height: 40,
                child: PencilPhotoPlate(
                  index: i,
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
            for (var i = 0; i < 20; i++)
              const SizedBox(
                width: 120,
                child: PencilNote(child: SizedBox(height: 20)),
              ),
          ],
        ),
      ),
    );
    // Four plate seeds times paper and line, one note.
    expect(PencilPictureCache.length, lessThanOrEqualTo(9));
  });

  test('a wide card outline lifts the pencil at most once', () {
    for (var seed = 1; seed < 40; seed++) {
      final poly = [
        for (final p in [
          const Offset(2, 2),
          const Offset(380, 2),
          const Offset(380, 120),
          const Offset(2, 120),
        ])
          p,
      ];
      final spy = _PathSpy();
      pencilOutline(
        spy,
        poly,
        const Color(0xFF000000),
        alpha: 1,
        secondAlpha: 0,
        seed: seed,
      );
      final pieces = spy.paths.first.computeMetrics().length;
      expect(pieces, lessThanOrEqualTo(2), reason: 'seed $seed');
    }
  });

  test('the night plank is about a quarter darker than by day', () {
    final day = AppColors.light.plank.computeLuminance();
    final night = AppColors.dark.plank.computeLuminance();
    expect(night, lessThan(day * 0.8));
    expect(
      AppColors.dark.plankEdge.computeLuminance(),
      lessThan(night),
      reason: 'the front band stays darker than the face',
    );
  });

  test('the mug glyph has no cottage red', () {
    for (final rich in [false, true]) {
      final hues = PencilPaths.layers(
        PencilGlyph.mug,
        rich: rich,
      ).map((l) => l.hue);
      expect(hues, isNot(contains(PencilHue.cottage)), reason: 'rich $rich');
    }
  });

  testWidgets('the second gallery page has at most three doodles', (
    tester,
  ) async {
    await pumpGallery(tester, dark: false, page: 2);
    expect(
      find.byType(PencilDoodle).evaluate().length,
      lessThanOrEqualTo(PencilTokens.doodlesPerScreen),
    );
  });
}
