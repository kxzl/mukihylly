// Stage depth at rest (art pass 4, P1): the valley fold and the sheet edge
// of the floor, the wall's side supports, the stronger shadows, the resting
// lean behind its token, and a frozen run that plans late pieces.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/scene_art.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/scene/scene_diorama.dart';

import '../../helpers/bundled_fonts.dart';
import '../motion/motion_test_utils.dart';

const _shadow = Color(0x2E2A3A2E);
const _paper = Color(0xFFFFFFFF);
const _width = 400.0;

/// A floor sheet [gap] under its band, [lead] above it, painted at [scroll].
Future<void> _sheet(
  WidgetTester tester, {
  required double scroll,
  double gap = 200,
  double lead = 4,
}) async {
  final notifier = ValueNotifier<double>(scroll);
  addTearDown(notifier.dispose);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: CustomPaint(
          size: const Size(_width, 600),
          painter: FloorSheetPainter(
            scroll: notifier,
            gap: gap,
            lead: lead,
            paper: _paper,
            line: const Color(0xFF000000),
            shadow: _shadow,
          ),
        ),
      ),
    ),
  );
}

RenderBox _paintBox(WidgetTester tester) => tester.renderObject<RenderBox>(
  find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is FloorSheetPainter,
  ),
);

Rect _band(double top, double height) => Rect.fromLTWH(0, top, _width, height);

void main() {
  setUpAll(loadBundledFonts);
  tearDown(() {
    BookPreview.reset();
    BookTokens.restLean = false;
  });

  test('the shadows are stronger than the first pass: alpha and offset', () {
    expect(BookTokens.shadowAlpha(dark: false), 0.18);
    expect(BookTokens.shadowAlpha(dark: true), 0.26);
    expect(BookTokens.shadowOffset, const Offset(5, 6));
  });

  test('the resting lean is off by default', () {
    expect(BookTokens.restLean, isFalse);
    expect(BookTokens.restLeanDegrees, 8);
  });

  group('the floor sheet', () {
    testWidgets('at rest the crease is a valley fold: two stepped bands '
        'under the line, nothing above it', (tester) async {
      await _sheet(tester, scroll: 0);
      const top = 4 + 200.0;
      // In paint order: the paper, then exactly the valley (an edge shadow
      // above the line would be a rect of its own before the line).
      expect(
        _paintBox(tester),
        paints
          ..rect(rect: _band(top, 600 - top), color: _paper)
          ..rect(rect: _band(top, BookTokens.creaseBand), color: _shadow)
          ..rect(
            rect: _band(top + BookTokens.creaseBand, BookTokens.creaseBandStep),
            color: _shadow.withValues(
              alpha: _shadow.a * BookTokens.creaseBandStepAlpha,
            ),
          )
          ..line(),
      );
    });

    testWidgets('scrolled, it is a sheet edge: a flat shadow above the top '
        'and a thicker line, no valley', (tester) async {
      await _sheet(tester, scroll: 100);
      const top = 4 + 100.0;
      expect(
        _paintBox(tester),
        paints
          ..rect(rect: _band(top, 600 - top), color: _paper)
          ..rect(
            rect: _band(top - BookTokens.sheetEdgeShadow, 4),
            color: _shadow,
          )
          ..line(strokeWidth: BookTokens.sheetEdgeLine),
      );
    });

    testWidgets('it stops at the header band: the edge shadow stays in the '
        'lead', (tester) async {
      await _sheet(tester, scroll: 400);
      expect(
        _paintBox(tester),
        paints
          ..rect(rect: _band(4, 596), color: _paper)
          ..rect(rect: _band(0, BookTokens.sheetEdgeShadow), color: _shadow)
          ..line(),
      );
    });

    test('the valley turns into the edge over the ramp', () {
      expect(FloorSheetPainter.edgeAt(0), 0);
      expect(FloorSheetPainter.edgeAt(BookTokens.sheetEdgeRamp / 2), 0.5);
      expect(FloorSheetPainter.edgeAt(BookTokens.sheetEdgeRamp), 1);
      expect(FloorSheetPainter.edgeAt(400), 1);
      expect(FloorSheetPainter.edgeAt(-30), 0);
    });
  });

  group('the side supports', () {
    test('two flat triangles, vertical towards the wall, sloping out', () {
      const size = Size(200, 72);
      final path = gussetShape(size);
      // Foot of each triangle, on the floor line, at the outer corner.
      expect(path.contains(const Offset(2, 70)), isTrue);
      expect(path.contains(const Offset(198, 70)), isTrue);
      // Beside the wall at the top, and out past the slope: empty.
      expect(path.contains(const Offset(19, 10)), isTrue);
      expect(path.contains(const Offset(2, 10)), isFalse);
      expect(path.contains(const Offset(198, 10)), isFalse);
      // The middle is the wall's: nothing there.
      expect(path.contains(const Offset(100, 36)), isFalse);
      final bounds = path.getBounds();
      expect(bounds.top, 0);
      expect(bounds.bottom, 72);
    });

    Future<void> pumpPage(WidgetTester tester, BookCrease crease) {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(
        motionApp(
          home: BookPage(
            pageKey: 'depth',
            crease: crease,
            header: const BookHeader(title: 'Title'),
            slivers: const [SliverToBoxAdapter(child: SizedBox(height: 800))],
          ),
        ),
      );
    }

    Finder supports() => find.byWidgetPredicate(
      (w) => w is StandUp && w.shadow == const PaperShadow.path(gussetShape),
    );

    testWidgets('a tall wall has them, standing on the crease at each side '
        'of the panel', (tester) async {
      await pumpPage(tester, BookCrease.tall);
      expect(supports(), findsOneWidget);
      final rect = tester.getRect(supports());
      expect(rect.height, BookTokens.gussetHeight);
      expect(rect.bottom, closeTo(0.36 * 800, 0.01), reason: 'on the crease');
      expect(
        rect.left,
        BookGutter.width + BookTokens.wallInset - BookTokens.gussetReach,
      );
      expect(
        rect.right,
        400 -
            BookTokens.stackEdge -
            BookTokens.wallInset +
            BookTokens.gussetReach,
      );
      // They stand up with the strips, and cast a flat shadow.
      expect(tester.widget<StandUp>(supports()).depth, BookDepth.far);
    });

    testWidgets('a low wall has shorter ones, a header-band wall none', (
      tester,
    ) async {
      await pumpPage(tester, BookCrease.low);
      final low = tester.getRect(supports());
      expect(low.height, lessThanOrEqualTo(BookTokens.gussetHeight));
      expect(low.height, greaterThan(0));
      tester.view.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.platformDispatcher.clearAllTestValues);
      await pumpPage(tester, BookCrease.low);
      await tester.pump();
      expect(supports(), findsNothing);
    });
  });

  testWidgets('at night the crease and the sheet edge use the dark flat ink, '
      'by day the shared shadow ink', (tester) async {
    Future<Color> shadowOf(ThemeData theme) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        motionApp(
          theme: theme,
          home: BookPage(
            pageKey: 'night',
            crease: BookCrease.tall,
            header: const BookHeader(title: 'Title'),
            slivers: const [SliverToBoxAdapter(child: SizedBox(height: 800))],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final sheet = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .whereType<FloorSheetPainter>()
          .single;
      return sheet.shadow;
    }

    expect(await shadowOf(AppTheme.dark), BookTokens.creaseBandNight);
    final day = await shadowOf(AppTheme.light);
    expect(day, isNot(BookTokens.creaseBandNight));
    expect(day.a, BookTokens.shadowAlphaDay);
  });

  group('the resting lean', () {
    const art = SceneArt(
      sky: 'sc/sky.webp',
      front: 2,
      strips: [
        SceneStrip(file: 'sc/s0.webp', y: 0.1, x: 0, w: 1),
        SceneStrip(file: 'sc/s1.webp', y: 0.05, x: 0, w: 1),
      ],
    );

    Future<void> pumpStrips(WidgetTester tester, double scroll) async {
      final notifier = ValueNotifier<double>(scroll);
      addTearDown(notifier.dispose);
      await tester.pumpWidget(
        motionApp(
          home: SizedBox(
            width: 400,
            height: 800,
            child: SceneDiorama(
              art: art,
              layers: SceneLayers.strips,
              scroll: notifier,
            ),
          ),
        ),
      );
    }

    Matrix4 stripMatrix(WidgetTester tester) => tester
        .widget<Transform>(
          find
              .descendant(
                of: find.byKey(const ValueKey('diorama-strip-1')),
                matching: find.byType(Transform),
              )
              .first,
        )
        .transform;

    testWidgets('off: strips are upright at the top of the page', (
      tester,
    ) async {
      await pumpStrips(tester, 0);
      expect(stripMatrix(tester).isIdentity(), isTrue);
    });

    testWidgets('on: strips are tipped back at rest, and the scroll lean '
        'runs on from that angle', (tester) async {
      BookTokens.restLean = true;
      await pumpStrips(tester, 0);
      final rest = stripMatrix(tester);
      expect(rest.isIdentity(), isFalse);
      expect(
        rest.storage,
        SceneDiorama.leanMatrix(BookTokens.restLeanDegrees).storage,
      );
      // A top corner leans away: perspective shrinks it towards the centre.
      final top = MatrixUtils.transformPoint(rest, const Offset(-200, -100));
      expect(top.dx.abs(), lessThan(200));
      await pumpStrips(tester, SceneDiorama.maxScroll);
      final full = stripMatrix(tester);
      final base = Matrix4.translationValues(
        0,
        -SceneDiorama.maxScroll * BookDepth.mid.parallax,
        0,
      )..multiply(SceneDiorama.leanMatrix(BookTokens.leanDegrees));
      expect(full.storage, base.storage);
    });
  });

  group('a run frozen at one frame (the web preview)', () {
    Widget scope({required bool second, required bool folding}) => motionApp(
      home: BookStandUpScope(
        stand: const AlwaysStoppedAnimation<double>(0),
        folding: folding,
        child: Column(
          children: [
            const StandUp(
              depth: BookDepth.floor,
              child: SizedBox(key: ValueKey('early'), height: 20, width: 20),
            ),
            if (second)
              const StandUp(
                depth: BookDepth.wall,
                child: SizedBox(key: ValueKey('late'), height: 20, width: 20),
              ),
          ],
        ),
      ),
    );

    bool tipped(WidgetTester tester, String key) {
      final box = tester
          .renderObjectList<RenderMotionPoseBox>(
            find.ancestor(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(MotionPoseBox),
            ),
          )
          .first;
      return box.mode == MotionPoseMode.play &&
          box.pose.writeTransform(
            Matrix4.identity(),
            box.animation.value,
            box.size,
          );
    }

    testWidgets('a piece built after the plan (the scene arrives) lies '
        'flat like the others, it does not stand at once', (tester) async {
      await tester.pumpWidget(scope(second: false, folding: false));
      await tester.pump();
      expect(tipped(tester, 'early'), isTrue);
      await tester.pumpWidget(scope(second: true, folding: false));
      await tester.pump();
      expect(tipped(tester, 'late'), isTrue);
      expect(tipped(tester, 'early'), isTrue);
    });
  });
}
