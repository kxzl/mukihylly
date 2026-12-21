import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/widgets/flyby_target.dart';
import 'package:mukihylly/ui/widgets/pet_critter.dart';

Widget app(Widget child, {bool reduced = false}) => MaterialApp(
  theme: AppTheme.light,
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(400, 700),
      disableAnimations: reduced,
    ),
    child: Scaffold(body: child),
  ),
);

PencilCritter critter(WidgetTester t) =>
    t.widget<PencilCritter>(find.byType(PencilCritter));

void main() {
  setUp(() => PetCritter.random = math.Random(1));

  testWidgets('a tap plays the small move once and the pet rests again', (
    t,
  ) async {
    await t.pumpWidget(
      app(
        const Center(
          child: PetCritter(PencilCritterKind.catSleeping, label: 'Cat'),
        ),
      ),
    );
    expect(critter(t).pose, 0);
    await t.tap(find.byType(PetCritter));
    await t.pump(const Duration(milliseconds: 50));
    expect(critter(t).pose, 1, reason: 'opens an eye');
    await t.pump(const Duration(milliseconds: 200));
    expect(critter(t).pose, 2, reason: 'flicks its tail');
    await t.pump(const Duration(milliseconds: 600));
    expect(critter(t).pose, 0);
    expect(t.hasRunningAnimations, isFalse, reason: 'it does not loop');
  });

  testWidgets('it is a button of at least 48 dp with its label', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      app(
        const Center(
          child: PetCritter(
            PencilCritterKind.bird,
            label: 'Bird. Double tap to say hello.',
          ),
        ),
      ),
    );
    final size = t.getSize(find.byType(PetCritter));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    expect(
      t.getSemantics(find.byType(PetCritter)),
      matchesSemantics(
        label: 'Bird. Double tap to say hello.',
        isButton: true,
        hasTapAction: true,
        hasEnabledState: false,
      ),
    );
    handle.dispose();
  });

  testWidgets('reduced motion: no move, a 150 ms dip in opacity on a tap', (
    t,
  ) async {
    await t.pumpWidget(
      app(
        const Center(
          child: PetCritter(PencilCritterKind.dogSleeping, label: 'Dog'),
        ),
        reduced: true,
      ),
    );
    await t.tap(find.byType(PetCritter));
    await t.pump();
    await t.pump(const Duration(milliseconds: 75));
    expect(critter(t).pose, 0, reason: 'the pose never changes');
    expect(find.byType(FadeTransition), findsWidgets);
    final fade = t.widgetList<FadeTransition>(find.byType(FadeTransition));
    expect(fade.any((f) => f.opacity.value < 0.7), isTrue);
    await t.pump(const Duration(milliseconds: 200));
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('the hedgehog curls into a ball on a tap and walks again', (
    t,
  ) async {
    await t.pumpWidget(
      app(
        const Center(
          child: PetCritter(PencilCritterKind.hedgehog, label: 'Hedgehog'),
        ),
      ),
    );
    expect(critter(t).pose, 0);
    final rest = t.getTopLeft(find.byType(PencilCritter));
    await t.tap(find.byType(PetCritter));
    await t.pump(const Duration(milliseconds: 50));
    expect(critter(t).pose, 1, reason: 'a ball');
    await t.pump(const Duration(milliseconds: 350));
    expect(
      (t.getTopLeft(find.byType(PencilCritter)) - rest).dx.abs(),
      closeTo(4, 0.5),
      reason: 'it rolls about 4 dp',
    );
    await t.pump(const Duration(milliseconds: 150));
    expect(critter(t).pose, 2, reason: 'nose up: it sniffs');
    await t.pump(const Duration(milliseconds: 400));
    expect(critter(t).pose, 0);
    expect(t.getTopLeft(find.byType(PencilCritter)), rest);
    expect(t.hasRunningAnimations, isFalse, reason: 'it does not loop');
  });

  testWidgets('the fox smiles, ducks out of sight and ignores a second tap', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      app(const Center(child: PetCritter(PencilCritterKind.fox, label: 'Fox'))),
    );
    expect(find.bySemanticsLabel('Fox'), findsOneWidget);
    await t.tap(find.byType(PetCritter));
    await t.pump(const Duration(milliseconds: 100));
    expect(critter(t).pose, 1, reason: 'eyes shut');
    final high = t.getTopLeft(find.byType(PencilCritter)).dy;
    await t.pump(const Duration(milliseconds: 400));
    expect(t.getTopLeft(find.byType(PencilCritter)).dy, greaterThan(high));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(PencilCritter), findsNothing, reason: 'gone');
    expect(find.bySemanticsLabel('Fox'), findsNothing);
    expect(t.hasRunningAnimations, isFalse);
    handle.dispose();
  });

  testWidgets('reduced motion: the fox fades out in 150 ms and stays out', (
    t,
  ) async {
    await t.pumpWidget(
      app(
        const Center(child: PetCritter(PencilCritterKind.fox, label: 'Fox')),
        reduced: true,
      ),
    );
    expect(critter(t).pose, 0);
    await t.tap(find.byType(PetCritter));
    await t.pump();
    await t.pump(const Duration(milliseconds: 75));
    expect(critter(t).pose, 0, reason: 'no smile, no move');
    final fade = t.widgetList<FadeTransition>(find.byType(FadeTransition));
    expect(fade.any((f) => f.opacity.value < 0.7), isTrue);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(PencilCritter), findsNothing);
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('reduced motion: the hedgehog stays drawn and dips on a tap', (
    t,
  ) async {
    await t.pumpWidget(
      app(
        const Center(
          child: PetCritter(PencilCritterKind.hedgehog, label: 'Hedgehog'),
        ),
        reduced: true,
      ),
    );
    await t.tap(find.byType(PetCritter));
    await t.pump();
    await t.pump(const Duration(milliseconds: 75));
    expect(critter(t).pose, 0);
    final fade = t.widgetList<FadeTransition>(find.byType(FadeTransition));
    expect(fade.any((f) => f.opacity.value < 0.7), isTrue);
    await t.pump(const Duration(milliseconds: 200));
    expect(find.byType(PencilCritter), findsOneWidget);
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('the hedgehog and the fox are labelled buttons of 48 dp', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    for (final kind in [PencilCritterKind.hedgehog, PencilCritterKind.fox]) {
      await t.pumpWidget(
        app(Center(child: PetCritter(kind, label: 'Label of $kind'))),
      );
      expect(
        t.getSemantics(find.byType(PetCritter)),
        matchesSemantics(
          label: 'Label of $kind',
          isButton: true,
          hasTapAction: true,
          hasEnabledState: false,
        ),
      );
      final size = t.getSize(find.byType(PetCritter));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      // The drawing itself is not in the semantics tree.
      expect(find.bySemanticsLabel(RegExp('Label of')), findsOneWidget);
    }
    handle.dispose();
  });

  group('the bird flyby', () {
    Widget scene({bool reduced = false, bool withMug = true}) => app(
      Stack(
        children: [
          if (withMug)
            const Positioned(
              left: 220,
              top: 200,
              child: FlybyTarget(child: SizedBox.square(dimension: 100)),
            ),
          const Positioned(
            left: 20,
            top: 500,
            child: PetCritter(
              PencilCritterKind.bird,
              label: 'Bird',
              flyby: true,
            ),
          ),
        ],
      ),
      reduced: reduced,
    );

    Future<void> tapFive(WidgetTester t) async {
      for (var i = 0; i < 5; i++) {
        await t.tap(find.byType(PetCritter));
        await t.pump(const Duration(milliseconds: 20));
      }
    }

    testWidgets('five quick taps fly it onto the mug and back', (t) async {
      await t.pumpWidget(scene());
      expect(find.byType(PencilCritter), findsOneWidget);
      await tapFive(t);
      // In the overlay, not on the perch.
      await t.pump(const Duration(milliseconds: 600));
      final flying = find.descendant(
        of: find.byType(Overlay),
        matching: find.byType(PencilCritter),
      );
      expect(flying, findsWidgets);
      final inFlight = t.getTopLeft(flying.first);
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 200));
      final landed = t.getTopLeft(flying.first);
      expect(landed.dx, greaterThan(220), reason: 'on the mug, to the right');
      expect(landed.dy, lessThan(300), reason: 'level with the mug top');
      expect(inFlight, isNot(landed));
      await t.pump(const Duration(milliseconds: 4000));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(PencilCritter), findsOneWidget);
      expect(
        t.getTopLeft(find.byType(PencilCritter)).dx,
        closeTo(20, 1),
        reason: 'back on its perch',
      );
      expect(t.hasRunningAnimations, isFalse);
    });

    testWidgets('four taps and a pause start nothing', (t) async {
      await t.pumpWidget(scene());
      for (var i = 0; i < 4; i++) {
        await t.tap(find.byType(PetCritter));
        await t.pump(const Duration(milliseconds: 1000));
      }
      await t.pump(const Duration(milliseconds: 1500));
      await t.tap(find.byType(PetCritter));
      await t.pump(const Duration(milliseconds: 1000));
      expect(find.byType(PencilCritter), findsOneWidget);
    });

    testWidgets('with no mug on screen it hops on the spot', (t) async {
      await t.pumpWidget(scene(withMug: false));
      await tapFive(t);
      await t.pump(const Duration(milliseconds: 500));
      final flying = find.descendant(
        of: find.byType(Overlay),
        matching: find.byType(PencilCritter),
      );
      expect(flying, findsWidgets);
      expect(t.getTopLeft(flying.first).dx, closeTo(20, 1));
      await t.pump(const Duration(seconds: 6));
      expect(find.byType(PencilCritter), findsOneWidget);
    });

    testWidgets('reduced motion: it only fades, never moves in between', (
      t,
    ) async {
      await t.pumpWidget(scene(reduced: true));
      await tapFive(t);
      final flying = find.descendant(
        of: find.byType(Overlay),
        matching: find.byType(PencilCritter),
      );
      for (var ms = 0; ms < 3800; ms += 100) {
        await t.pump(const Duration(milliseconds: 100));
        if (flying.evaluate().isEmpty) break;
        final at = t.getTopLeft(flying.first);
        expect(
          at.dx == 20 || at.dx > 220,
          isTrue,
          reason: 'only the perch or the mug, at ${ms + 100} ms',
        );
      }
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(PencilCritter), findsOneWidget);
    });
  });
}
