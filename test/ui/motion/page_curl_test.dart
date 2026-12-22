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

  void show(int i) => setState(() => index = i);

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

/// The page that turns, or null when none does.
PageCurl? _curl(WidgetTester tester) {
  for (final c in tester.widgetList<PageCurl>(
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
      expect(_area(gone.keep), closeTo(0, 1));
    });

    test('the held corner lifts first, and the paper folds half way to it', () {
      for (final top in [false, true]) {
        final corner = Offset(page.width, top ? 0 : page.height);
        for (final t in [0.1, 0.3, 0.5, 0.7, 0.9]) {
          final g = CurlGeometry(page, t, CurlGrip(lift: 200, top: top));
          final reason = 'top $top, $t';
          expect(g.held.dx, closeTo(page.width * (1 - 2 * t), 0.01));
          expect(
            g.back.any((p) => (p - g.held).distance < 0.01),
            isTrue,
            reason: reason,
          );
          final fold = Offset.lerp(corner, g.held, 0.5)!;
          expect((g.middle - fold).distance, lessThan(0.01));
          // The mirror lays the page's corner where the hand has it.
          expect(
            (MatrixUtils.transformPoint(g.mirror, corner) - g.held).distance,
            lessThan(0.01),
            reason: reason,
          );
        }
      }
    });

    test('the paper never leaves the spine: the corner stays within the '
        "sheet's width of it, and the spine side turns last", () {
      for (final top in [false, true]) {
        final spine = Offset(0, top ? 0 : page.height);
        for (var t = 0.0; t <= 1; t += 0.05) {
          final g = CurlGeometry(page, t, CurlGrip(lift: 900, top: top));
          expect(
            (g.held - spine).distance,
            lessThanOrEqualTo(page.width + 0.01),
            reason: '$t',
          );
        }
        // Half way over, all of the spine still lies flat.
        final g = CurlGeometry(page, 0.45, CurlGrip(lift: 60, top: top));
        for (final p in [Offset.zero, Offset(0, page.height)]) {
          expect(g.keep.any((k) => (k - p).distance < 0.01), isTrue);
        }
      }
    });

    test('one frame of the back: seven draws, three clips, no '
        'saveLayer', () {
      final colors = PaperInk(
        back: AppColors.light.card,
        edge: AppColors.light.pencil,
        ink: AppColors.light.inkFixed,
        shadow: AppColors.light.inkFixed.withValues(alpha: 0.18),
      );
      for (final t in [0.2, 0.5, 0.8]) {
        final canvas = _Counter();
        CurlPainter.paintPaper(
          canvas,
          page,
          CurlGeometry(page, t),
          t,
          colors,
          print: (canvas) => canvas.drawColor(Colors.red, BlendMode.srcOver),
        );
        expect(canvas.saveLayers, 0);
        expect(canvas.clips, 3);
        // Two shadows, the paper, its print, two bends and the edge.
        expect(canvas.draws, 7);
      }
    });
  });

  group('tab change', () {
    testWidgets('forward: the old page turns away over the new one in '
        '300 ms', (tester) async {
      final tabs = await _pumpTabs(tester);
      await tester.tap(find.text('tab 2 on 0'));
      await tester.pump();
      final curl = _curl(tester)!;
      await tester.pump(ms(1)); // the clock's first tick
      expect(curl.turn.value, 0);
      for (final at in [75, 150, 225]) {
        await tester.pump(ms(75));
        expect(
          curl.turn.value,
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

    testWidgets('back: the earlier page comes back over the one being left, '
        'which stays on the spine', (tester) async {
      await _pumpTabs(tester);
      await tester.tap(find.text('tab 2 on 0'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('tab 0 on 2'));
      await tester.pump();
      await tester.pump(ms(1));
      final curl = _curl(tester)!;
      expect(curl.turn.value, 1, reason: 'still turned away');
      expect(
        find.descendant(
          of: find.byWidget(curl),
          matching: find.text('button 0'),
        ),
        findsOneWidget,
        reason: 'the page that moves is the one coming back',
      );
      await tester.pump(ms(150));
      expect(curl.turn.value, closeTo(0.5, 0.05));
      await tester.pumpAndSettle();
      expect(find.text('button 0').hitTestable(), findsOneWidget);
      expect(find.text('button 2'), findsNothing);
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

    testWidgets('a tap on the page being left, while it turns, goes back from '
        'where it is', (tester) async {
      final tabs = await _pumpTabs(tester);
      await tester.tap(find.text('tab 1 on 0'));
      await tester.pump();
      await tester.pump(ms(1));
      await tester.pump(ms(150));
      final curl = _curl(tester)!;
      final at = curl.turn.value;
      tabs.show(0);
      await tester.pump();
      expect(curl.turn.value, closeTo(at, 0.02), reason: 'no jump');
      await tester.pumpAndSettle();
      expect(find.text('button 0').hitTestable(), findsOneWidget);
      expect(_curl(tester), isNull);
    });

    testWidgets('reduced motion: a 150 ms fade, nothing turns', (tester) async {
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
