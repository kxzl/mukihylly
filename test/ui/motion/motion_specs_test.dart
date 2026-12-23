import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_motion.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';

import 'motion_test_utils.dart';

void main() {
  const AppMotion normal = AppMotion.standard;

  group('durations match the style guide', () {
    test('page turn is 280 ms and under 300 ms', () {
      expect(normal.pageTurn, ms(280));
      expect(normal.pageTurn, lessThan(normal.popSettle));
    });

    test('pop-up, note and hop timings', () {
      expect(normal.popUp, ms(220));
      expect(normal.popStagger, ms(40));
      expect(normal.popSettle, ms(300));
      expect(normal.noteIn, ms(220));
      expect(normal.noteOut, ms(180));
      expect(normal.hop, ms(200));
    });

    test('reduced motion is a 150 ms fade for every effect', () {
      const AppMotion r = AppMotion.reducedMotion;
      expect(r.fade, ms(150));
      for (final Duration d in <Duration>[
        r.pageTurn,
        r.popUp,
        r.noteIn,
        r.noteOut,
        r.hop,
      ]) {
        expect(d, ms(150));
      }
      expect(r.popStagger, Duration.zero);
    });
  });

  group('stagger plan', () {
    test('keeps the 40 ms step while it fits', () {
      expect(normal.popUpStagger(1), Duration.zero);
      expect(normal.popUpStagger(2), ms(40));
      expect(normal.popUpStagger(3), ms(40));
    });

    test('the last item is done within 300 ms for any count', () {
      for (int n = 1; n <= 200; n++) {
        expect(
          normal.popUpTotal(n),
          lessThanOrEqualTo(normal.popSettle),
          reason: '$n items',
        );
      }
      expect(normal.popUpTotal(3), ms(300));
    });

    test('with reduced motion nothing is staggered', () {
      const AppMotion r = AppMotion.reducedMotion;
      expect(r.popUpDelay(5, 10), Duration.zero);
      expect(r.popUpTotal(10), ms(150));
    });
  });

  group('values the kit keeps for itself', () {
    test('toast holds 4 s, 10 s with Undo, peel-off eases in', () {
      expect(MotionSpecs.noteHold, ms(4000));
      expect(MotionSpecs.noteHoldError, ms(10000));
      expect(MotionSpecs.noteHoldUndo, ms(10000));
      expect(MotionSpecs.noteHoldStamp, ms(4400));
      expect(MotionSpecs.noteOutCurve.transform(0.5), lessThan(0.5));
    });
  });
}
