import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/motion/motion_pose.dart';
import 'package:mukihylly/theme/app_motion.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';

const Size page = Size(400, 800);

Matrix4 write(MotionPose pose, double t, {Size size = page}) {
  final Matrix4 m = Matrix4.identity();
  pose.writeTransform(m, t, size);
  return m;
}

void main() {
  group('PageTurnPose', () {
    const PageTurnPose pose = PageTurnPose();

    test('starts hidden, past 90 degrees', () {
      expect(pose.opacityAt(0), 0);
      expect(pose.opacityAt(1), 1);
    });

    test('lies flat at the end and has no transform', () {
      expect(pose.writeTransform(Matrix4.identity(), 1, page), isFalse);
    });

    test('turns around the left edge with perspective', () {
      final Matrix4 m = write(pose, 0.5);
      // The spine (x = 0) does not move.
      final Offset spine = MatrixUtils.transformPoint(m, const Offset(0, 400));
      expect(spine.dx, closeTo(0, 1e-6));
      expect(spine.dy, closeTo(400, 1e-6));
      // The free edge swings towards the spine side: it moves left and grows.
      final Offset edge = MatrixUtils.transformPoint(m, const Offset(400, 400));
      expect(edge.dx, lessThan(400));
      // Perspective is present.
      expect(m.storage[11], isNot(0));
    });

    test('is hidden exactly while the back would show', () {
      expect(pose.opacityAt(0.05), 0);
      expect(pose.opacityAt(0.5), 1);
    });
  });

  group('PopUpPose', () {
    final PopUpPose pose = PopUpPose(
      Interval(0.2, 0.8, curve: AppMotion.standard.popCurve),
    );

    test('waits for its delay, then rises, then rests', () {
      expect(pose.opacityAt(0.1), 0);
      expect(pose.opacityAt(0.5), inExclusiveRange(0, 1.0001));
      expect(pose.opacityAt(0.9), 1);
      expect(pose.writeTransform(Matrix4.identity(), 0.9, page), isFalse);
    });

    test('starts at scale 0.9 on the bottom edge', () {
      final Matrix4 m = write(pose, 0.0);
      // The bottom centre stays put.
      final Offset foot = MatrixUtils.transformPoint(m, const Offset(200, 800));
      expect(foot.dx, closeTo(200, 1e-6));
      expect(foot.dy, closeTo(800, 1e-6));
      // The top centre moved down by about a tenth of the height.
      final Offset top = MatrixUtils.transformPoint(m, const Offset(200, 0));
      // About 80 for the scale; the 4 degree lean back pulls it further down.
      expect(top.dy, greaterThan(80));
      expect(top.dy, lessThan(160));
    });
  });

  group('HopPose', () {
    const HopPose pose = HopPose();

    test('grows to 1.12 in the middle and returns to rest', () {
      expect(pose.writeTransform(Matrix4.identity(), 0, page), isFalse);
      expect(pose.writeTransform(Matrix4.identity(), 1, page), isFalse);
      final Matrix4 m = write(pose, 0.5);
      expect(m.storage[0], closeTo(AppMotion.hopScale, 1e-9));
      expect(pose.opacityAt(0.5), 1);
    });
  });

  group('StickyNotePose', () {
    const StickyNotePose pose = StickyNotePose();

    test('flips down around the top edge, then peels off and fades', () {
      expect(pose.opacityAt(0), 0);
      expect(pose.opacityAt(1), 1);
      expect(pose.writeTransform(Matrix4.identity(), 1, page), isFalse);
      expect(pose.opacityAt(2), closeTo(0, 1e-9));
      final Matrix4 peel = write(pose, 2);
      final Offset pin = MatrixUtils.transformPoint(peel, const Offset(200, 0));
      expect(pin.dx, closeTo(200 + MotionSpecs.notePeelDx, 1e-6));
      expect(pin.dy, closeTo(MotionSpecs.notePeelDy, 1e-6));
    });

    test('a tilted note keeps its tilt at rest', () {
      const StickyNotePose tilted = StickyNotePose(tilt: 0.03);
      expect(tilted.writeTransform(Matrix4.identity(), 1, page), isTrue);
    });
  });

  group('fade poses', () {
    test('FadePose with an early end finishes early', () {
      const FadePose fade = FadePose(end: 0.5);
      expect(fade.opacityAt(0.25), closeTo(0.5, 1e-9));
      expect(fade.opacityAt(0.5), 1);
      expect(fade.opacityAt(1), 1);
    });

    test('FadeInOutPose goes up over 0 to 1 and down over 1 to 2', () {
      const FadeInOutPose fade = FadeInOutPose();
      expect(fade.opacityAt(0), 0);
      expect(fade.opacityAt(1), 1);
      expect(fade.opacityAt(1.5), closeTo(0.5, 1e-9));
      expect(fade.opacityAt(2), 0);
    });
  });

  group('same picture as the CSS prototype', () {
    // The prototype is CSS: z comes towards the eye, perspective() is -1/d.
    // The kit uses Flutter's convention (+1/d, rotations of the other sign).
    // Both must put every point of the page in the same place.
    Matrix4 persp(double d) => Matrix4.identity()..setEntry(3, 2, -1 / d);

    const List<Offset> points = <Offset>[
      Offset(0, 0),
      Offset(400, 0),
      Offset(400, 800),
      Offset(0, 800),
      Offset(200, 400),
      Offset(300, 100),
    ];

    void expectSame(Matrix4 mine, Matrix4 css) {
      for (final Offset p in points) {
        final Offset a = MatrixUtils.transformPoint(mine, p);
        final Offset b = MatrixUtils.transformPoint(css, p);
        expect(a.dx, closeTo(b.dx, 1e-6));
        expect(a.dy, closeTo(b.dy, 1e-6));
      }
    }

    test('page turn: perspective(1200) rotateY(-100deg * (1 - e))', () {
      const PageTurnPose pose = PageTurnPose();
      for (final double t in <double>[0.3, 0.5, 0.7, 0.9]) {
        final double angle =
            -100 *
            3.141592653589793 /
            180 *
            (1 - Curves.easeInOut.transform(t));
        final Matrix4 css = Matrix4.identity()
          ..translateByDouble(200, 400, 0, 1)
          ..multiply(persp(1200))
          ..translateByDouble(-200, 0, 0, 1)
          ..rotateY(angle)
          ..translateByDouble(0, -400, 0, 1);
        expectSame(write(pose, t), css);
      }
    });

    test('pop-up: perspective(600) rotateX(4deg) scale(0.9) on the foot', () {
      final PopUpPose pose = PopUpPose(Curves.linear);
      const double t = 0.25;
      final double lean = 4 * 3.141592653589793 / 180 * (1 - t);
      final double scale = 0.9 + 0.1 * t;
      final Matrix4 css = Matrix4.identity()
        ..translateByDouble(200, 800, 0, 1)
        ..multiply(persp(600))
        ..rotateX(lean)
        ..scaleByDouble(scale, scale, 1, 1)
        ..translateByDouble(-200, -800, 0, 1);
      expectSame(write(pose, t), css);
    });

    test(
      'sticky note: perspective(500) rotateX(-85deg * (1 - e)) from the top',
      () {
        const StickyNotePose pose = StickyNotePose(inCurve: Curves.linear);
        const double t = 0.4;
        final double flip = -85 * 3.141592653589793 / 180 * (1 - t);
        final Matrix4 css = Matrix4.identity()
          ..translateByDouble(200, 0, 0, 1)
          ..multiply(persp(500))
          ..rotateX(flip)
          ..translateByDouble(-200, 0, 0, 1);
        expectSame(write(pose, t), css);
      },
    );
  });

  group('page turn on a wide screen', () {
    const PageTurnPose pose = PageTurnPose();
    const Size wide = Size(1400, 900);

    test('every frame is finite and the edge never passes the eye', () {
      for (double t = 0.05; t <= 1; t += 0.05) {
        final Matrix4 m = Matrix4.identity();
        if (pose.opacityAt(t) == 0) continue;
        if (!pose.writeTransform(m, t, wide)) continue;
        for (final Offset p in const <Offset>[
          Offset(1400, 0),
          Offset(1400, 450),
          Offset(1400, 900),
          Offset(700, 450),
        ]) {
          final Offset q = MatrixUtils.transformPoint(m, p);
          expect(q.dx.isFinite && q.dy.isFinite, isTrue, reason: 't=$t');
          expect(q.dx.abs(), lessThan(10000), reason: 't=$t');
          // w stays positive: x moves smoothly, it never flips sign through
          // infinity. The free edge is left of the spine's far side.
          expect(q.dx, lessThan(1400 * 3), reason: 't=$t');
        }
      }
    });

    test('a frame near edge-on is sane at 1400 px', () {
      final Matrix4 m = write(pose, 0.15, size: wide);
      final Offset edge = MatrixUtils.transformPoint(
        m,
        const Offset(1400, 450),
      );
      expect(edge.dx, greaterThan(-4200));
      expect(edge.dx, lessThan(1400));
    });

    test('phones keep the 1200 eye, wide screens get 1.5 times the width', () {
      expect(PageTurnPose.perspectiveFor(390), 1200);
      expect(PageTurnPose.perspectiveFor(800), 1200);
      expect(PageTurnPose.perspectiveFor(1400), 2100);
    });
  });
}
