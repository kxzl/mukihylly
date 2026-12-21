import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/motion/squirrel_plan.dart';

void main() {
  group('SquirrelPlan', () {
    const plan = SquirrelPlan();

    test('slides up, bites, and slips away, in under two seconds', () {
      expect(plan.total, lessThan(2000));
      final start = plan.at(0);
      expect(start.opacity, 0);
      expect(start.drop, SquirrelPlan.dropDistance);
      final seated = plan.at(SquirrelPlan.slideIn);
      expect(seated.opacity, 1);
      expect(seated.drop, 0);
      final gone = plan.at(plan.total);
      expect(gone.opacity, 0);
      expect(gone.drop, SquirrelPlan.dropDistance);
    });

    test('the nut goes up and down with each bite', () {
      final poses = [
        for (final ms in SquirrelPlan.bites) plan.at(ms + 10).pose,
      ];
      expect(poses, [1, 0, 1, 0, 1]);
    });

    test('stands still between the last bite and the way out', () {
      for (var ms = 1000; ms < SquirrelPlan.biteEnd; ms += 100) {
        final frame = plan.at(ms);
        expect((frame.opacity, frame.drop, frame.pose), (1.0, 0.0, 1));
      }
    });

    test('under reduced motion nothing moves: it stands, then fades', () {
      const still = SquirrelPlan(reduced: true);
      expect(still.total, SquirrelPlan.stillHold + SquirrelPlan.stillFade);
      for (var ms = 0; ms <= SquirrelPlan.stillHold; ms += 250) {
        final frame = still.at(ms);
        expect((frame.opacity, frame.drop, frame.pose), (1.0, 0.0, 1));
      }
      expect(still.at(SquirrelPlan.stillHold + 75).opacity, closeTo(0.5, 0.01));
      expect(still.at(still.total).opacity, 0);
    });
  });
}
