import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/ui_scale.dart';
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

    testWidgets('with Remove animations on, the still visit keeps its length', (
      t,
    ) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await t.pumpWidget(scene(reduced: true));
      await tapFive(t);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(
        t.getTopLeft(find.byType(PencilCritter)).dx,
        greaterThan(200),
        reason: 'still on the mug',
      );
      await t.pumpAndSettle();
    });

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

    testWidgets('the page is turned away under it: it goes home, and does not '
        'hang in the air', (t) async {
      Widget page({required bool shown}) =>
          TickerMode(enabled: shown, child: scene());
      await t.pumpWidget(app(page(shown: true)));
      await tapFive(t);
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpWidget(app(page(shown: false)));
      await t.pump();
      expect(find.byType(PencilCritter), findsOneWidget);
      expect(t.getTopLeft(find.byType(PencilCritter)).dx, closeTo(20, 1));
      await t.pumpWidget(app(page(shown: true)));
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(PencilCritter), findsOneWidget);
      expect(t.takeException(), isNull);
      // And it can fly again.
      await tapFive(t);
      await t.pump(const Duration(milliseconds: 1400));
      expect(
        t.getTopLeft(find.byType(PencilCritter).last).dx,
        greaterThan(200),
      );
      await t.pumpAndSettle();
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

    testWidgets('at Extra large it still finds the mug on the right', (
      t,
    ) async {
      t.view
        ..physicalSize = const Size(400, 700)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) =>
              UiScaleZoom(size: UiSize.extraLarge, child: child!),
          home: const Scaffold(
            body: Stack(
              children: [
                // Laid out 308 dp wide, drawn 1.3 times bigger.
                Positioned(
                  left: 200,
                  top: 100,
                  child: FlybyTarget(child: SizedBox.square(dimension: 90)),
                ),
                Positioned(
                  left: 20,
                  top: 400,
                  child: PetCritter(
                    PencilCritterKind.bird,
                    label: 'Bird',
                    flyby: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tapFive(t);
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 800));
      final flying = find.byType(PencilCritter);
      final mug = t.getRect(find.byType(FlybyTarget));
      final bird = t.getRect(flying.first);
      expect(bird.center.dx, greaterThan(mug.center.dx), reason: 'the handle');
      expect(bird.center.dx, lessThan(mug.right + 10));
      expect(bird.bottom, closeTo(mug.top + mug.height * 0.34, 16));
      await t.pump(const Duration(seconds: 6));
    });
  });
}
