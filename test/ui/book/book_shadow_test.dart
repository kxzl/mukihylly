// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart' show PillPainter;

import '../../helpers/bundled_fonts.dart';
import '../motion/motion_test_utils.dart';

Path _square(Size size) => Path()..addRect(Offset.zero & size);

/// One 100 x 100 floor piece with a path shadow, centred on the 800 x 600
/// test screen, on a page whose stand value is [stand].
Widget _piece(Animation<double> stand, {Widget? child}) => motionApp(
  home: BookStandUpScope(
    stand: stand,
    child: Center(
      child: StandUp(
        depth: BookDepth.floor,
        shadow: const PaperShadow.path(_square),
        child: child ?? const SizedBox(width: 100, height: 100),
      ),
    ),
  ),
);

Finder get _shadowShape => find.descendant(
  of: find.byType(StandUpShadow),
  matching: find.byType(CustomPaint),
);

RenderMotionPoseBox _shadowBox(WidgetTester tester) =>
    tester.renderObject<RenderMotionPoseBox>(
      find.descendant(
        of: find.byType(StandUpShadow),
        matching: find.byType(MotionPoseBox),
      ),
    );

void main() {
  setUpAll(loadBundledFonts);

  _tierBehindPressable();
  _nestedSilhouette();

  group('the flat shadow folds with its piece', () {
    const piece = Rect.fromLTWH(350, 250, 100, 100);

    testWidgets('standing: the whole outline at the full offset', (
      tester,
    ) async {
      await tester.pumpWidget(_piece(kAlwaysCompleteAnimation));
      expect(
        tester.getRect(_shadowShape),
        piece.shift(BookTokens.shadowOffset),
      );
    });

    testWidgets('lying flat: no shadow is drawn', (tester) async {
      await tester.pumpWidget(_piece(kAlwaysDismissedAnimation));
      await tester.pump();
      final box = _shadowBox(tester);
      expect(box.mode, MotionPoseMode.play);
      expect(opacityOf(box), 0);
    });

    testWidgets('half way: squashed onto the hinge, its offset shrunk the '
        'same', (tester) async {
      await tester.pumpWidget(_piece(const AlwaysStoppedAnimation(0.25)));
      final rect = tester.getRect(_shadowShape);
      final p = rect.height / piece.height;
      expect(p, greaterThan(0));
      expect(p, lessThan(1));
      expect(rect.width, piece.width);
      expect(
        rect.left,
        closeTo(piece.left + BookTokens.shadowOffset.dx * p, 1e-6),
      );
      expect(
        rect.bottom,
        closeTo(piece.bottom + BookTokens.shadowOffset.dy * p, 1e-6),
      );
      expect(opacityOf(_shadowBox(tester)), 1);
    });

    testWidgets('a resting piece whose outline changes draws its new '
        'shadow', (tester) async {
      Widget cut(Path Function(Size) shape) => DieCut(
        silhouette: shape,
        child: const SizedBox(width: 100, height: 100),
      );
      Path tri(Size s) => Path()
        ..moveTo(0, s.height)
        ..lineTo(s.width / 2, 0)
        ..lineTo(s.width, s.height)
        ..close();
      await tester.pumpWidget(
        motionApp(
          home: Center(
            child: StandUp(depth: BookDepth.floor, child: cut(_square)),
          ),
        ),
      );
      final before = tester.widget<CustomPaint>(_shadowShape).painter!;
      await tester.pumpWidget(
        motionApp(
          home: Center(
            child: StandUp(depth: BookDepth.floor, child: cut(tri)),
          ),
        ),
      );
      final after = tester.widget<CustomPaint>(_shadowShape).painter!;
      expect(after.shouldRepaint(before), isTrue);
    });
  });

  group('the pop-up kit pieces cast their cut shadow', () {
    const style = PencilStyle.light;
    final c = style.colors;
    Path? shape(Widget piece, Size size) =>
        StandUp.shadowShape(const PaperShadow.cut(), piece, size, style);

    test('die-cut mug, print, step, chosen chip, primary pull-tab, critter, '
        'tree', () {
      final pieces = <(Widget, Size)>[
        (PencilMug(color: c.lamp, dieCut: true), const Size(96, 96)),
        (
          PencilMugPrint(size: 100, child: const SizedBox()),
          const Size(100, 100),
        ),
        (const PencilPlank(step: true), const Size(300, 26)),
        (
          PencilChip(label: 'a', selected: true, onSelected: (_) {}),
          const Size(80, 36),
        ),
        (
          PencilButton(label: 'a', onPressed: () {}, pullTab: true),
          const Size(160, 48),
        ),
        (
          const PencilCritter(PencilCritterKind.catSitting),
          PencilCritter.defaultSize(PencilCritterKind.catSitting),
        ),
        (
          const PencilFrameTree(height: 200),
          Size(PencilFrameTree.widthOf(200), 200),
        ),
      ];
      for (final (piece, size) in pieces) {
        final path = shape(piece, size);
        expect(path, isNotNull, reason: '${piece.runtimeType}');
        final bounds = path!.getBounds();
        expect(bounds.width, greaterThan(size.width / 3));
        expect(
          (Offset.zero & size)
              .inflate(PencilPopUp.dieCutMargin + 1)
              .contains(bounds.center),
          isTrue,
        );
      }
    });

    test('printed and plain pieces cast none', () {
      expect(
        shape(
          PencilChip(label: 'a', selected: false, onSelected: (_) {}),
          const Size(80, 36),
        ),
        isNull,
      );
      expect(shape(PencilMug(color: c.lamp), const Size(96, 96)), isNull);
      expect(shape(const SizedBox(), const Size(96, 96)), isNull);
    });

    testWidgets('a chosen chip in a StandUp leaves its shadow to it', (
      tester,
    ) async {
      PillPainter pill() => tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(PencilChip),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((w) => w.painter)
          .whereType<PillPainter>()
          .single;
      final chip = PencilChip(label: 'a', selected: true, onSelected: (_) {});
      await tester.pumpWidget(motionApp(home: Center(child: chip)));
      expect(pill().standing, isTrue, reason: 'alone: its own small shadow');
      await tester.pumpWidget(
        motionApp(
          home: Center(
            child: StandUp(depth: BookDepth.floor, child: chip),
          ),
        ),
      );
      expect(pill().standing, isFalse);
      expect(_shadowShape, findsOneWidget);
    });
  });

  testWidgets('a moving kit piece draws from the image tier, a resting one '
      'from its picture', (tester) async {
    await tester.runAsync(PencilGrain.ensure);
    PencilImageCache.clear();
    addTearDown(PencilImageCache.clear);
    final controller = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(milliseconds: 500),
      value: 1,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      motionApp(
        home: BookStandUpScope(
          stand: controller,
          child: Center(
            child: SizedBox.square(
              dimension: 96,
              child: StandUp(
                depth: BookDepth.floor,
                child: Builder(
                  builder: (context) => PencilMug(
                    color: context.pencil.colors.lamp,
                    dieCut: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(PencilImageCache.length, 0, reason: 'at rest: the picture');
    controller.forward(from: 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(PencilImageCache.length, 1);
    final drawn = PencilImageCache.hits + PencilImageCache.misses;
    expect(drawn, greaterThan(0));
    await tester.pumpAndSettle();
    // At rest it records its picture again; the image tier is not read.
    final atRest = PencilImageCache.hits + PencilImageCache.misses;
    await tester.pumpWidget(
      motionApp(
        home: BookStandUpScope(
          stand: controller,
          child: Center(
            child: SizedBox.square(
              dimension: 96,
              child: StandUp(
                depth: BookDepth.floor,
                child: PencilMug(color: PencilStyle.light.colors.heart),
              ),
            ),
          ),
        ),
      ),
    );
    expect(PencilImageCache.hits + PencilImageCache.misses, atRest);
  });
}

void _tierBehindPressable() {
  testWidgets('a mug behind a PencilPressable (its own repaint boundary) '
      'draws from the image tier while it moves, and the cache is let go '
      'when the change ends', (tester) async {
    await tester.runAsync(PencilGrain.ensure);
    PencilImageCache.clear();
    addTearDown(PencilImageCache.clear);
    final controller = AnimationController(
      vsync: const TestVSync(),
      duration: const Duration(milliseconds: 500),
      value: 1,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      motionApp(
        home: BookStandUpScope(
          stand: controller,
          child: Center(
            child: StandUp(
              depth: BookDepth.floor,
              child: PencilPressable(
                onTap: () {},
                builder: (context, press, lift, focused) => SizedBox.square(
                  dimension: 96,
                  child: PencilMug(
                    color: PencilStyle.light.colors.lamp,
                    dieCut: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(PencilImageCache.length, 0, reason: 'at rest: the picture');
    controller.forward(from: 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(PencilImageCache.length, 1, reason: 'moving: one raster');
    await tester.pumpAndSettle();
    expect(PencilImageCache.length, 0, reason: 'let go when it lands');
  });
}

void _nestedSilhouette() {
  testWidgets('a die-cut mug deeper inside a StandUp (as in a MugPicture) '
      'hands its outline to the shadow, at its place', (tester) async {
    await tester.pumpWidget(
      motionApp(
        home: Center(
          child: StandUp(
            depth: BookDepth.floor,
            child: Padding(
              padding: const EdgeInsets.only(left: 20),
              child: SizedBox.square(
                dimension: 96,
                child: PencilMug(
                  color: PencilStyle.light.colors.lamp,
                  dieCut: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final paint = tester.widget<CustomPaint>(_shadowShape);
    final recorder = PictureRecorderSpy();
    final shadowBox = tester.getSize(_shadowShape);
    paint.painter!.paint(recorder.canvas, shadowBox);
    final mug = PencilMug(
      color: PencilStyle.light.colors.lamp,
      dieCut: true,
    ).silhouetteFor(const Size(96, 96), PencilStyle.light)!;
    expect(recorder.paths, hasLength(1));
    final got = recorder.paths.single.getBounds();
    final want = mug.getBounds().shift(const Offset(20, 0));
    expect(got.left, closeTo(want.left, 1e-3));
    expect(got.top, closeTo(want.top, 1e-3));
    expect(got.right, closeTo(want.right, 1e-3));
    expect(got.bottom, closeTo(want.bottom, 1e-3));
  });
}

/// A canvas that keeps the paths drawn on it.
class PictureRecorderSpy {
  final List<Path> paths = [];
  late final Canvas canvas = _SpyCanvas(paths);
}

class _SpyCanvas implements Canvas {
  _SpyCanvas(this.paths);

  final List<Path> paths;

  @override
  void drawPath(Path path, Paint paint) => paths.add(path);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
