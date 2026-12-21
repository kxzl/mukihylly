import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/motion/flyby_plan.dart';
import 'package:mukihylly/ui/motion/pet_moves.dart';
import 'package:mukihylly/ui/pencil/pencil_critters.dart';

void main() {
  group('PetMove', () {
    test('every critter has a move that starts and ends on a still frame', () {
      for (final kind in PencilCritterKind.values) {
        final move = PetMove.of(kind);
        expect(move.frames, isNotEmpty, reason: '$kind');
        expect(move.length, inInclusiveRange(300, 1000), reason: '$kind');
        final last = move.frameAt(move.length);
        // The fox ducks out of sight instead of coming back.
        if (!move.ducks) {
          expect(last.pose, 0, reason: '$kind ends on its plain picture');
        }
        expect(
          move.frames.map((f) => f.at).toList(),
          orderedEquals([...move.frames.map((f) => f.at)]..sort()),
        );
      }
    });

    test(
      'the cat opens an eye, flicks its tail and ear, then sleeps again',
      () {
        final move = PetMove.of(PencilCritterKind.catSleeping);
        expect(
          [
            for (final ms in [0, 200, 350, 500, 650]) move.frameAt(ms).pose,
          ],
          [1, 2, 3, 1, 0],
        );
      },
    );

    test('the bird ends with a hop and lands as the perched bird', () {
      final move = PetMove.of(PencilCritterKind.bird);
      expect(move.frameAt(650).kind, PencilCritterKind.birdHop);
      expect(move.frameAt(850).kind, PencilCritterKind.bird);
    });

    test('the cat that sits hops: a rise that comes back to 0', () {
      final move = PetMove.of(PencilCritterKind.catSitting);
      expect(move.riseAt(0), 0);
      expect(move.riseAt(move.length ~/ 2), closeTo(move.hop, 0.01));
      expect(move.riseAt(move.length), 0);
      expect(PetMove.of(PencilCritterKind.dogSitting).riseAt(300), 0);
    });

    test('the hedgehog curls, rolls 4 dp out and back, uncurls and sniffs', () {
      final move = PetMove.of(PencilCritterKind.hedgehog);
      expect(move.length, 800);
      expect(
        [
          for (final ms in [0, 300, 500, 600, 700, 790]) move.frameAt(ms).pose,
        ],
        [1, 1, 2, 0, 2, 0],
        reason: 'ball, ball, nose up, walk, nose up, walk',
      );
      expect(move.rollAt(0), 0);
      expect(move.rollAt(400), closeTo(4, 0.01));
      expect(move.rollAt(800), 0);
      expect(move.ducks, isFalse);
    });

    test('the fox smiles, then ducks all the way down and stays there', () {
      final move = PetMove.of(PencilCritterKind.fox);
      expect(move.ducks, isTrue);
      expect(move.frameAt(0).pose, 1, reason: 'eyes shut');
      expect(move.downAt(0), 0);
      expect(move.downAt(move.duckFrom!), 0);
      expect(move.downAt(500), inExclusiveRange(0, 1));
      expect(move.downAt(move.length), 1);
    });
  });

  group('FlybyPlan', () {
    const from = Offset(40, 500);
    const to = Offset(260, 300);
    const plan = FlybyPlan(from: from, to: to);

    test('crouches on the perch, flies on an arc, lands, sits, hops home', () {
      expect(plan.at(0).topLeft, from);
      expect(plan.at(0).pose, 3);
      final mid = plan.at(550);
      expect(mid.kind, PencilCritterKind.birdHop);
      expect(
        mid.topLeft.dy,
        lessThan((from.dy + to.dy) / 2),
        reason: 'the arc bows above the straight line',
      );
      expect(plan.at(FlybyPlan.flightEnd + 10).topLeft, to);
      expect(plan.at(2000).pose, 1, reason: 'tilts its head while it sits');
      expect(plan.at(3500).pose, 0);
      expect(plan.at(plan.total).topLeft, from);
      expect(plan.at(plan.total).kind, PencilCritterKind.bird);
    });

    test('with no mug it hops on the spot', () {
      const spot = FlybyPlan(from: from, to: from, onSpot: true);
      final mid = spot.at(550);
      expect(mid.topLeft.dx, from.dx);
      expect(mid.topLeft.dy, lessThan(from.dy));
      expect(spot.at(spot.total).topLeft, from);
    });

    test('reduced motion never flies: it fades out, in and back', () {
      const reduced = FlybyPlan(from: from, to: to, reduced: true);
      expect(reduced.total, lessThan(plan.total));
      for (var ms = 0; ms <= reduced.total; ms += 25) {
        final p = reduced.at(ms);
        expect(
          p.topLeft == from || p.topLeft == to,
          isTrue,
          reason: 'only the two places, at $ms ms',
        );
        expect(p.angle, 0);
        expect(p.kind, PencilCritterKind.bird);
      }
      expect(reduced.at(0).opacity, 1);
      expect(reduced.at(FlybyPlan.fade).opacity, 0);
      expect(reduced.at(1000).topLeft, to);
      expect(reduced.at(1000).opacity, 1);
      expect(reduced.at(reduced.total).topLeft, from);
      expect(reduced.at(reduced.total).opacity, 1);
    });
  });
}
