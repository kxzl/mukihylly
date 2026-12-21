import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import 'motion_test_utils.dart';

/// A page with a label that [FlipbookFlick.play] changes, and a button.
class _Page extends StatefulWidget {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  String scene = 'meadow';
  int taps = 0;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surface,
    child: Column(
      children: [
        Text('scene $scene'),
        TextButton(
          onPressed: () => FlipbookFlick.play(
            context,
            change: () => setState(() => scene = 'harbour'),
          ),
          child: const Text('pick'),
        ),
        TextButton(onPressed: () => taps++, child: const Text('button')),
      ],
    ),
  );
}

Future<_PageState> _pump(
  WidgetTester tester, {
  bool reduced = false,
  ThemeData? theme,
  bool wrapped = true,
}) async {
  tester.view
    ..physicalSize = const Size(360, 740)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    motionApp(
      reduced: reduced,
      theme: theme,
      home: wrapped ? const FlipbookFlick(child: _Page()) : const _Page(),
    ),
  );
  return tester.state<_PageState>(find.byType(_Page));
}

/// The flick painter over the page, or null when none plays.
FlickPainter? _flick(WidgetTester tester) {
  for (final p in tester.widgetList<CustomPaint>(find.byType(CustomPaint))) {
    final f = p.foregroundPainter;
    if (f is FlickPainter) return f;
  }
  return null;
}

/// Counts draw and `saveLayer` calls.
class _Counter implements Canvas {
  int draws = 0;
  int saveLayers = 0;

  @override
  void saveLayer(Rect? bounds, Paint paint) => saveLayers++;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName.toString().contains('draw')) draws++;
    return null;
  }
}

void main() {
  test('the old page and two loose sheets start 70 ms apart and are all '
      'edge-on by 320 ms', () {
    expect(FlickMotion.total, 320);
    expect(FlickMotion.sheets, 2);
    for (var i = 0; i <= FlickMotion.sheets; i++) {
      final start = (i * FlickMotion.stagger).toDouble();
      expect(FlickPainter.turnOf(i, start), 0, reason: 'sheet $i');
      expect(FlickPainter.turnOf(i, start + 1), greaterThan(0));
      expect(FlickPainter.turnOf(i, 320), 1, reason: 'sheet $i');
    }
    for (final a in FlickMotion.sheetAlpha) {
      expect(a, inInclusiveRange(0.3, 0.4));
    }
  });

  testWidgets('without a flick above, the change runs at once', (tester) async {
    final page = await _pump(tester, wrapped: false);
    await tester.tap(find.text('pick'));
    expect(page.scene, 'harbour');
  });

  testWidgets('a pick keeps the old page, changes, and riffles over the new '
      'page in 320 ms', (tester) async {
    final page = await _pump(tester);
    await tester.tap(find.text('pick'));
    expect(page.scene, 'meadow', reason: 'the old page is kept first');
    await tester.pump();
    expect(page.scene, 'harbour');
    await tester.pump();
    final flick = _flick(tester)!;
    expect(flick.reduced, isFalse);
    expect(flick.animation.value, 0);
    expect(find.text('scene harbour'), findsOneWidget, reason: 'live under');
    // The loose sheets show the new page once it has been painted.
    await tester.pump(ms(80));
    expect(_flick(tester)!.fresh, isNotNull);
    for (final at in [160, 240]) {
      await tester.pump(ms(80));
      expect(
        flick.animation.value,
        closeTo(at / FlickMotion.total, 0.01),
        reason: '$at ms',
      );
    }
    await tester.pump(ms(80));
    await tester.pump(ms(1));
    await tester.pump();
    expect(_flick(tester), isNull, reason: 'gone at 320 ms, no picture kept');
    expect(tester.takeException(), isNull);
  });

  testWidgets('taps reach the new page at 0 ms, and jump the flick to its '
      'end', (tester) async {
    final page = await _pump(tester);
    await tester.tap(find.text('pick'));
    await tester.pump();
    await tester.pump();
    expect(_flick(tester), isNotNull);
    await tester.tap(find.text('button'));
    expect(page.taps, 1);
    await tester.pump();
    expect(_flick(tester), isNull);
  });

  testWidgets('reduced motion: the old page fades out in 150 ms, nothing '
      'moves', (tester) async {
    await _pump(tester, reduced: true);
    await tester.tap(find.text('pick'));
    await tester.pump();
    await tester.pump();
    final flick = _flick(tester)!;
    expect(flick.reduced, isTrue);
    await tester.pump(ms(75));
    expect(flick.animation.value, closeTo(0.5, 0.01));
    // One draw: the old picture at the fade's paint alpha. No transform.
    final canvas = _Counter();
    flick.paintAt(canvas, const Size(360, 740), 0.5);
    expect(canvas.draws, 1);
    expect(canvas.saveLayers, 0);
    await tester.pump(ms(75));
    await tester.pump(ms(1));
    await tester.pump();
    expect(_flick(tester), isNull);
  });

  testWidgets('one frame is a few flat draws and no saveLayer; dark theme '
      'with no exceptions', (tester) async {
    await _pump(tester, theme: AppTheme.dark);
    await tester.tap(find.text('pick'));
    await tester.pump();
    await tester.pump();
    final flick = _flick(tester)!;
    expect(flick.colors.back, AppColors.dark.card);
    for (final t in [0.0, 0.3, 0.6, 0.9]) {
      final canvas = _Counter();
      flick.paintAt(canvas, const Size(360, 740), t);
      expect(canvas.saveLayers, 0);
      expect(canvas.draws, lessThan(100), reason: '$t');
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('the painter repaints only for a new picture or colour', () {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(Rect.largest, Paint());
    final image = recorder.endRecording().toImageSync(4, 4);
    addTearDown(image.dispose);
    final colors = PaperInk(
      back: AppColors.light.card,
      hatch: AppColors.light.paperEdge,
      edge: AppColors.light.pencil,
      ink: AppColors.light.inkFixed,
      shadow: AppColors.light.inkFixed,
    );
    FlickPainter make({ui.Image? fresh}) => FlickPainter(
      animation: kAlwaysDismissedAnimation,
      old: image,
      fresh: fresh,
      reduced: false,
      colors: colors,
    );
    expect(make().shouldRepaint(make()), isFalse);
    expect(make(fresh: image).shouldRepaint(make()), isTrue);
  });
}
