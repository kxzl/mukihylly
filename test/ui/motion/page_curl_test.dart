// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';

import 'motion_test_utils.dart';

const Size page = Size(360, 740);

double _area(List<Offset> poly) {
  var a = 0.0;
  for (var i = 0; i < poly.length; i++) {
    final p = poly[i], q = poly[(i + 1) % poly.length];
    a += p.dx * q.dy - q.dx * p.dy;
  }
  return a.abs() / 2;
}

/// Three plain pages, each with a button that counts its taps.
class _Tabs extends StatefulWidget {
  const _Tabs();

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  int index = 0;
  final List<int> taps = [0, 0, 0];

  @override
  Widget build(BuildContext context) => BookTurnSwitcher(
    index: index,
    count: 3,
    builder: (context, i) => ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          for (var t = 0; t < 3; t++)
            TextButton(
              onPressed: () => setState(() => index = t),
              child: Text('tab $t on $i'),
            ),
          TextButton(onPressed: () => taps[i]++, child: Text('button $i')),
        ],
      ),
    ),
  );
}

Future<_TabsState> _pumpTabs(
  WidgetTester tester, {
  bool reduced = false,
  ThemeData? theme,
}) async {
  tester.view
    ..physicalSize = page
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    motionApp(home: const _Tabs(), reduced: reduced, theme: theme),
  );
  await tester.pumpAndSettle();
  return tester.state<_TabsState>(find.byType(_Tabs));
}

/// The curl of the page being left, or null when none curls.
RenderPageCurl? _curl(WidgetTester tester) {
  for (final c in tester.renderObjectList<RenderPageCurl>(
    find.byType(PageCurl, skipOffstage: false),
  )) {
    if (c.active) return c;
  }
  return null;
}

/// Counts what a frame paints: draw calls and `saveLayer` calls.
class _Counter implements Canvas {
  int draws = 0;
  int saveLayers = 0;
  int clips = 0;

  @override
  void saveLayer(Rect? bounds, Paint paint) => saveLayers++;

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) => clips++;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final name = invocation.memberName.toString();
    if (name.contains('draw')) draws++;
    return null;
  }
}

void main() {
  group('CurlGeometry', () {
    test('flat at 0, gone at 1', () {
      final flat = CurlGeometry(page, 0);
      expect(_area(flat.keep), closeTo(page.width * page.height, 1));
      expect(_area(flat.back), closeTo(0, 1e-6));
      final gone = CurlGeometry(page, 1);
      expect(_area(gone.keep), closeTo(0, 1e-6));
      expect(_area(gone.back), closeTo(0, 1e-6));
    });

    test('the bottom right corner lifts first; the back rolls, at most 22 % '
        'of the width from the fold', () {
      for (final e in [0.1, 0.3, 0.5, 0.7, 0.9]) {
        final g = CurlGeometry(page, e);
        expect(g.back.length, greaterThanOrEqualTo(3), reason: '$e');
        final keep = Path()..addPolygon(g.keep, true);
        expect(keep.contains(const Offset(359, 739)), isFalse, reason: '$e');
        // Every point of the back lies within the roll of the fold line,
        // which is the edge the back shares with the flat part.
        final dir = const Offset(-1, -CurlTokens.slope);
        final n = dir / dir.distance;
        final fold = g.back.map((p) => p.dx * n.dx + p.dy * n.dy);
        final span =
            fold.reduce((a, b) => a > b ? a : b) -
            fold.reduce((a, b) => a < b ? a : b);
        expect(
          span,
          lessThanOrEqualTo(page.width * CurlTokens.roll + 0.01),
          reason: '$e',
        );
      }
      // The flat part only shrinks.
      var last = double.infinity;
      for (var e = 0.0; e <= 1; e += 0.05) {
        final a = _area(CurlGeometry(page, e).keep);
        expect(a, lessThanOrEqualTo(last + 1e-6));
        last = a;
      }
    });

    test('mirrored: the bottom left corner lifts first', () {
      final g = CurlGeometry(page, 0.2, mirrored: true);
      final keep = Path()..addPolygon(g.keep, true);
      expect(keep.contains(const Offset(1, 739)), isFalse);
      expect(keep.contains(const Offset(359, 739)), isTrue);
    });

    test('one frame of the back: a few flat draws, two clips, no '
        'saveLayer', () {
      final colors = PaperInk(
        back: AppColors.light.card,
        hatch: AppColors.light.paperEdge,
        edge: AppColors.light.pencil,
        ink: AppColors.light.inkFixed,
        shadow: AppColors.light.inkFixed.withValues(alpha: 0.18),
      );
      var most = 0;
      for (final e in [0.2, 0.5, 0.8]) {
        final g = CurlGeometry(page, e);
        final canvas = _Counter();
        RenderPageCurl.paintBack(
          canvas,
          page,
          g,
          Path()..addPolygon(g.keep, true),
          colors,
        );
        expect(canvas.saveLayers, 0);
        expect(canvas.clips, 2);
        if (canvas.draws > most) most = canvas.draws;
      }
      // Shadow, fill, edge and the hatch strokes that cross the back.
      expect(most, lessThan(140));
    });
  });

  group('tab change', () {
    testWidgets('the old page curls away from its bottom right corner over '
        'the new one in 300 ms', (tester) async {
      final tabs = await _pumpTabs(tester);
      await tester.tap(find.text('tab 2 on 0'));
      await tester.pump();
      final curl = _curl(tester)!;
      expect(curl.mirrored, isFalse);
      await tester.pump(ms(1)); // the clock's first tick
      expect(curl.animation.value, 0);
      for (final at in [75, 150, 225]) {
        await tester.pump(ms(75));
        expect(
          curl.animation.value,
          closeTo(BookMotion.curlCurve.transform(at / BookMotion.total), 0.02),
          reason: '$at ms',
        );
      }
      await tester.pump(ms(75));
      await tester.pump(ms(1));
      expect(_curl(tester), isNull, reason: 'done at 300 ms, no layer left');
      expect(tabs.index, 2);
      expect(find.text('button 0'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('to a lower tab it curls from the bottom left', (tester) async {
      await _pumpTabs(tester);
      await tester.tap(find.text('tab 2 on 0'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('tab 0 on 2'));
      await tester.pump();
      expect(_curl(tester)!.mirrored, isTrue);
      await tester.pumpAndSettle();
    });

    testWidgets('the new page takes taps at 0 ms; the curl takes none', (
      tester,
    ) async {
      final tabs = await _pumpTabs(tester);
      await tester.tap(find.text('tab 1 on 0'));
      await tester.pump();
      expect(_curl(tester), isNotNull);
      // The old page still covers all of the screen: the tap goes through
      // it to the new page's button.
      await tester.tapAt(
        tester.getCenter(find.text('button 1', skipOffstage: false)),
      );
      expect(tabs.taps, [0, 1, 0]);
    });

    testWidgets('a second tap jumps the running change to its end', (
      tester,
    ) async {
      await _pumpTabs(tester);
      await tester.tap(find.text('tab 1 on 0'));
      await tester.pump();
      await tester.pump(ms(60));
      expect(_curl(tester), isNotNull);
      await tester.tapAt(const Offset(300, 700));
      await tester.pump();
      expect(_curl(tester), isNull);
      expect(find.text('button 0'), findsNothing);
    });

    testWidgets('reduced motion: a 150 ms fade, nothing curls', (tester) async {
      await _pumpTabs(tester, reduced: true);
      await tester.tap(find.text('tab 1 on 0'));
      await tester.pump();
      await tester.pump(ms(1)); // the clock's first tick
      await tester.pump(ms(75));
      expect(_curl(tester), isNull);
      final fading = poseBoxes(tester)
          .where((b) => b.mode == MotionPoseMode.play)
          .toList();
      expect(fading, hasLength(1));
      expect(fading.single.pose, isA<FadePose>());
      expect(opacityOf(fading.single), closeTo(0.5, 0.05));
      await tester.pump(ms(76));
      await tester.pump();
      expect(find.text('button 0'), findsNothing);
    });

    testWidgets('no exceptions in the dark theme; the back is the night '
        'cut-out paper', (tester) async {
      await _pumpTabs(tester, theme: AppTheme.dark);
      await tester.tap(find.text('tab 1 on 0'));
      await tester.pump();
      await tester.pump(ms(150));
      final curl = _curl(tester)!;
      expect(curl.colors.back, AppColors.dark.card);
      expect(
        curl.colors.shadow.a,
        closeTo(BookTokens.shadowAlpha(dark: true), 0.01),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
