import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/icons/pencil_types.dart';
import 'package:mukihylly/ui/motion/flipbook_flick.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/scene_scope.dart';
import 'package:mukihylly/ui/screens/scenery/tipped_print.dart';
import 'package:mukihylly/ui/screens/settings/printed_panel.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';
import 'package:mukihylly/ui/screens/settings/setting_segments.dart';
import 'package:mukihylly/ui/widgets/scene_dim.dart';
import 'package:mukihylly/ui/screens/scenery/scene_plate.dart';

import '../../helpers/fake_catalog.dart';

Future<CollectionStore> pumpScenery(
  WidgetTester tester, {
  AppSettings settings = const AppSettings(),
  Random? random,
}) async {
  tester.view.physicalSize = const Size(800, 8000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = fakeCollection(settings: settings);
  addTearDown(store.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
      random: random,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(AppRoutes.scenery);
  await tester.pumpAndSettle();
  return store;
}

/// A pencil icon of [glyph].
Finder pencil(PencilGlyph glyph) =>
    find.byWidgetPredicate((w) => w is PencilIcon && w.glyph == glyph);

/// A session whose collection could not be read: nothing is saved.
class _ReadOnly extends CollectionStore {
  _ReadOnly()
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    addTearDown(dispose);
  }

  @override
  bool get readOnly => true;
}

void main() {
  for (final (name, target) in [
    ('a scene', () => find.byKey(const ValueKey('pencil-northern-lights'))),
    ('a style', () => find.text(Strings.sceneStyleInk)),
  ]) {
    testWidgets('$name in a session that saves nothing says so', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 8000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = _ReadOnly()
        ..value = CollectionState(settings: const AppSettings(), loaded: true);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.scenery);
      await tester.pumpAndSettle();
      int said() => find.text(Strings.collectionReadOnly).evaluate().length;
      final before = said();

      await tester.tap(target().first);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(said(), before + 1);
      await tester.pumpAndSettle(const Duration(seconds: 15));
    });
  }

  group('plates', () {
    testWidgets('a choice saved for a replaced scene stands on the new one', (
      tester,
    ) async {
      final store = await pumpScenery(
        tester,
        settings: const AppSettings(scenery: 'ink-paper-aurora'),
      );

      final chosen = tester
          .widgetList<ScenePlate>(find.byType(ScenePlate))
          .where((p) => p.selected);
      expect(chosen.map((p) => p.scene.id), ['pencil-northern-lights']);
      expect(store.value.settings.scenery, 'ink-paper-aurora');

      // A tap on it is the same choice, now saved with the new id.
      await tester.tap(find.byKey(const ValueKey('pencil-northern-lights')));
      await tester.pumpAndSettle();
      expect(store.value.settings.scenery, 'pencil-northern-lights');
    });

    testWidgets('every listed scene has one, and the random choice a mark', (
      tester,
    ) async {
      await pumpScenery(tester);

      expect(find.byType(ScenePlate), findsNWidgets(allScenes.length));
      // "Change each time" is chosen, so every scene is a print tipped into
      // the page, with its four paper corners.
      for (final scene in allScenes) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey(scene.id)),
            matching: find.byType(TippedPrint),
          ),
          findsOneWidget,
          reason: scene.id,
        );
      }
      expect(find.byType(PencilPhotoPlate), findsOneWidget, reason: 'shuffle');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey(AppSettings.randomScenery)),
          matching: pencil(PencilGlyph.shuffle),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the chosen scene shows a selected radio mark, the others an '
        'empty one', (tester) async {
      await pumpScenery(tester);

      bool selectedIn(Finder card) => tester
          .widget<PencilRadioMark>(
            find.descendant(of: card, matching: find.byType(PencilRadioMark)),
          )
          .selected;
      final random = find.byKey(const ValueKey(AppSettings.randomScenery));
      expect(selectedIn(random), isTrue);
      final marks = find
          .byType(PencilRadioMark)
          .evaluate()
          // The chosen chip has a check mark of its own.
          .where((e) => e.findAncestorWidgetOfExactType<PencilChip>() == null)
          .map((e) => (e.widget as PencilRadioMark).selected);
      expect(marks.where((s) => s), hasLength(1));
      expect(marks.where((s) => !s), isNotEmpty);
    });

    test('the shuffle arrows and the lock have no red', () {
      for (final glyph in [PencilGlyph.shuffle, PencilGlyph.lock]) {
        for (final rich in [false, true]) {
          expect(
            PencilPaths.layers(glyph, rich: rich).map((l) => l.hue),
            isNot(contains(PencilHue.cottage)),
            reason: '$glyph',
          );
        }
      }
    });

    testWidgets('a thumbnail shows the evening art in dark mode, never a '
        'dimmed day (art pass 2, N8)', (tester) async {
      await pumpScenery(
        tester,
        settings: const AppSettings(theme: ThemeSetting.dark),
      );

      final thumb = find.byType(ScenePlate).first;
      final dimmed = find.descendant(
        of: thumb,
        matching: find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == AppColors.dark.sceneDim,
        ),
      );
      final sky = tester.widget<Image>(
        find.descendant(of: thumb, matching: find.byType(Image)).first,
      );
      final asset = (sky.image as ResizeImage).imageProvider as AssetImage;
      expect(asset.assetName, endsWith('-dark.webp'));
      expect(dimmed, findsNothing);
    });
  });

  group('plates on the page', () {
    testWidgets('the chosen scene stands up, the others are tipped in', (
      tester,
    ) async {
      await pumpScenery(
        tester,
        settings: const AppSettings(scenery: 'pencil-sea-rocks'),
      );

      final chosen = find.byKey(const ValueKey('pencil-sea-rocks'));
      expect(
        find.descendant(of: chosen, matching: find.byType(StandUp)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: chosen, matching: find.byType(PencilPhotoPlate)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: chosen, matching: find.byType(TippedPrint)),
        findsNothing,
      );
      // The shuffle choice is no longer chosen: tipped in, not standing.
      final random = find.byKey(const ValueKey(AppSettings.randomScenery));
      expect(
        find.descendant(of: random, matching: find.byType(StandUp)),
        findsNothing,
      );
      expect(
        find.descendant(of: random, matching: find.byType(TippedPrint)),
        findsOneWidget,
      );
      // Every other scene: one print, four corners, nothing standing.
      for (final scene in allScenes.where((s) => s.id != 'pencil-sea-rocks')) {
        final plate = find.byKey(ValueKey(scene.id));
        expect(
          find.descendant(of: plate, matching: find.byType(TippedPrint)),
          findsOneWidget,
          reason: scene.id,
        );
        expect(
          find.descendant(of: plate, matching: find.byType(StandUp)),
          findsNothing,
          reason: scene.id,
        );
      }
      expect(TippedCornersPainter.corners(const Size(100, 70)), hasLength(4));
    });

    testWidgets('the text is printed flat: no tag, no card, no note', (
      tester,
    ) async {
      await pumpScenery(tester);

      expect(find.byType(PencilTag), findsNothing);
      expect(find.byType(PencilCard), findsNothing);
      expect(find.byType(PencilNote), findsNothing);
    });

    testWidgets('every scene is a tappable plate with its name printed under', (
      tester,
    ) async {
      await pumpScenery(tester);

      for (final scene in allScenes) {
        final plate = find.byKey(ValueKey(scene.id));
        expect(
          find.descendant(of: plate, matching: find.text(scene.title)),
          findsOneWidget,
          reason: scene.id,
        );
      }
      // The free and the tip scenes can be tapped, the treat scene cannot.
      PencilPressable pressable(String id) => tester.widget<PencilPressable>(
        find.descendant(
          of: find.byKey(ValueKey(id)),
          matching: find.byType(PencilPressable),
        ),
      );
      expect(pressable(treatScenes.first.id).onTap, isNull);
      expect(pressable(scenes.first.id).onTap, isNotNull);
      expect(pressable(scenes.first.id).semanticLabel, contains('Snowy'));
    });

    testWidgets('plates stand two to a row, level, of one width', (
      tester,
    ) async {
      await pumpScenery(tester);

      Rect rect(String id) => tester.getRect(
        find.descendant(
          of: find.byKey(ValueKey(id)),
          matching: find.byType(TippedPrint),
        ),
      );
      final first = rect(scenes[0].id);
      final second = rect(scenes[1].id);
      final third = rect(scenes[2].id);
      expect(first.top, second.top);
      expect(first.width, closeTo(second.width, 0.5));
      expect(second.left, greaterThan(first.right));
      expect(third.top, greaterThan(first.bottom));
      expect(third.left, first.left);
      // Wider than tall, and a real plate, not a stamp.
      expect(first.width / first.height, closeTo(scenePlateRatio, 0.01));
      expect(first.width, greaterThan(150));
    });

    testWidgets('the random choice has the short title; the treat plate '
        'shows its progress on two short lines', (tester) async {
      await pumpScenery(tester);

      expect(find.text(Strings.sceneryPlateRandomTitle), findsOneWidget);
      expect(find.text(Strings.sceneryRandomNote), findsOneWidget);
      final treat = find.byKey(ValueKey(treatScenes.first.id));
      // Two printed lines, one Text each, under the name.
      final lines = [
        for (final t in tester.widgetList<Text>(
          find.descendant(of: treat, matching: find.byType(Text)),
        ))
          t.data!,
      ];
      expect(lines, hasLength(3), reason: 'name and two lines');
      expect(lines[1], matches(RegExp(r'^\d+ of \d+ mugs$')));
      expect(lines[2], contains('left'));
    });

    testWidgets('the chosen plate has the radio mark in its corner, a locked '
        'one the lock badge and a paper wash over the real picture', (
      tester,
    ) async {
      await pumpScenery(
        tester,
        settings: const AppSettings(scenery: 'pencil-sea-rocks'),
      );

      final chosen = find.byKey(const ValueKey('pencil-sea-rocks'));
      final mark = find.descendant(
        of: chosen,
        matching: find.byType(PencilRadioMark),
      );
      expect(tester.widget<PencilRadioMark>(mark).selected, isTrue);
      final plate = tester.getRect(
        find.descendant(of: chosen, matching: find.byType(PencilPhotoPlate)),
      );
      final at = tester.getCenter(mark);
      expect(at.dx, greaterThan(plate.center.dx));
      expect(at.dy, lessThan(plate.center.dy));

      final locked = find.byKey(ValueKey(treatScenes.first.id));
      expect(
        find.descendant(of: locked, matching: find.byType(PencilRadioMark)),
        findsNothing,
      );
      expect(
        find.descendant(of: locked, matching: pencil(PencilGlyph.lock)),
        findsOneWidget,
      );
      final wash = find.descendant(
        of: locked,
        matching: find.byWidgetPredicate(
          (w) =>
              w is ColoredBox &&
              w.color == AppColors.light.card.withValues(alpha: .65),
        ),
      );
      expect(wash, findsOneWidget);
    });

    testWidgets('the style group and the cards do not overflow at 2.0', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 8000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = fakeCollection();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.scenery);
      await tester.pumpAndSettle();
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Every plate stays inside the 360 dp page, tags included.
      for (final scene in allScenes) {
        final r = tester.getRect(find.byKey(ValueKey(scene.id)));
        expect(r.left, greaterThanOrEqualTo(0), reason: scene.id);
        expect(r.right, lessThanOrEqualTo(360), reason: scene.id);
      }
      // The group titles are printed on the page, inside the 360 dp page.
      for (final title in [Strings.sceneryPencilNote, Strings.sceneryInkNote]) {
        expect(
          tester.getRect(find.text(title)).right,
          lessThanOrEqualTo(360),
          reason: title,
        );
        expect(
          tester.getSemantics(find.text(title)).flagsCollection.isHeader,
          isTrue,
          reason: title,
        );
      }
    });
  });

  group('style choice', () {
    testWidgets('works while the scene changes each time', (tester) async {
      final store = await pumpScenery(tester);

      for (final label in [
        Strings.sceneStylePencil,
        Strings.sceneStyleInk,
        Strings.sceneStyleBoth,
      ]) {
        expect(
          tester
              .widget<SettingSegment>(
                find.widgetWithText(SettingSegment, label),
              )
              .enabled,
          isTrue,
          reason: label,
        );
      }
      expect(find.text(Strings.sceneryStyleNote), findsOneWidget);
      await tester.tap(find.text(Strings.sceneStyleInk));
      await tester.pump();
      expect(store.value.settings.sceneStyle, SceneStyleSet.ink);
    });

    testWidgets('is hidden while a scene is fixed', (tester) async {
      final store = await pumpScenery(
        tester,
        settings: const AppSettings(scenery: 'pencil-sea-rocks'),
      );

      expect(find.byType(SettingSegment), findsNothing);
      expect(find.text(Strings.sceneryStyleHeading), findsNothing);
      expect(store.value.settings.sceneStyle, SceneStyleSet.pencil);
    });

    testWidgets('shows when "change each time" is picked', (tester) async {
      await pumpScenery(
        tester,
        settings: const AppSettings(scenery: 'pencil-sea-rocks'),
      );
      await tester.tap(find.byKey(const ValueKey(AppSettings.randomScenery)));
      await tester.pumpAndSettle();

      expect(find.text(Strings.sceneryStyleHeading), findsOneWidget);
      expect(
        tester
            .widget<SettingSegment>(
              find.widgetWithText(SettingSegment, Strings.sceneStyleInk),
            )
            .enabled,
        isTrue,
      );
    });
  });

  group('groups', () {
    testWidgets('two groups by style, each title printed on the page', (
      tester,
    ) async {
      await pumpScenery(tester);

      for (final title in [Strings.sceneryPencilNote, Strings.sceneryInkNote]) {
        expect(
          tester
              .widget<PencilSectionTitle>(
                find.ancestor(
                  of: find.text(title),
                  matching: find.byType(PencilSectionTitle),
                ),
              )
              .onScene,
          isFalse,
        );
      }
      // The pencil scenes come before the ink title, the ink scenes after.
      final inkY = tester.getTopLeft(find.text(Strings.sceneryInkNote)).dy;
      for (final scene in allScenes) {
        final y = tester.getTopLeft(find.byKey(ValueKey(scene.id))).dy;
        expect(
          scene.style == SceneStyleSet.ink ? y > inkY : y < inkY,
          isTrue,
          reason: scene.id,
        );
      }
    });

    testWidgets('a free scene has no second line', (tester) async {
      await pumpScenery(tester);

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('pencil-snowy-pond')),
          matching: find.byType(Text),
        ),
        findsOneWidget,
      );
    });
  });

  group('the random pick', () {
    testWidgets('uses the injected Random and the style choice', (
      tester,
    ) async {
      await pumpScenery(
        tester,
        settings: const AppSettings(sceneStyle: SceneStyleSet.ink),
        random: Random(42),
      );

      final session = SceneScope.of(tester.element(find.byType(Scaffold).last));
      final shown = session.current(
        const AppSettings(sceneStyle: SceneStyleSet.ink),
      );
      expect(shown.style, SceneStyleSet.ink);
      expect(
        shown,
        SceneSession(random: Random(42))
            .current(const AppSettings(sceneStyle: SceneStyleSet.ink)),
      );
    });
  });

  group('SceneDim', () {
    Future<void> pumpDim(WidgetTester tester, ThemeData theme) {
      return tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const SceneDim(child: SizedBox(width: 20, height: 20)),
        ),
      );
    }

    testWidgets('lays one flat colour over the scene in dark mode', (
      tester,
    ) async {
      await pumpDim(tester, AppTheme.dark);

      final box = tester.widget<ColoredBox>(
        find.descendant(
          of: find.byType(SceneDim),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(box.color, AppColors.dark.sceneDim);
      expect(find.byType(Opacity), findsNothing);
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('adds nothing in light mode', (tester) async {
      await pumpDim(tester, AppTheme.light);

      expect(
        find.descendant(
          of: find.byType(SceneDim),
          matching: find.byType(ColoredBox),
        ),
        findsNothing,
      );
    });
  });

  group('unlock rule', () {
    final rule = Strings.sceneryUnlockRule(10, 14);

    testWidgets('shows once, printed on the page above the pencil group, '
        'while a plate is locked; the plates keep their lines', (tester) async {
      await pumpScenery(tester);

      expect(rule, 'Add 10 mugs or wait 14 days to unlock scenes');
      final tag = find.ancestor(
        of: find.text(rule),
        matching: find.byType(PrintedPanel),
      );
      expect(tag, findsOneWidget);
      expect(find.text(rule), findsOneWidget);
      // Above the first group title, which holds the locked treat plate.
      final title = find.text(Strings.sceneryPencilNote);
      expect(
        tester.getRect(tag).bottom,
        lessThanOrEqualTo(tester.getRect(title).top + 4),
      );
      expect(
        tester.getRect(tag).top,
        greaterThan(
          tester.getRect(find.text(Strings.sceneryPlateRandomTitle)).bottom,
        ),
      );
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && (w.data?.startsWith('0 of 10 mugs') ?? false),
        ),
        findsOneWidget,
      );
    });

    testWidgets('is hidden when every plate is unlocked', (tester) async {
      await pumpScenery(
        tester,
        settings: AppSettings(
          unlockedScenes: [for (final s in allScenes) s.id],
        ),
      );

      expect(find.text(rule), findsNothing);
    });

    testWidgets('stays inside the page at text scale 2.0', (tester) async {
      tester.view.physicalSize = const Size(360, 8000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = fakeCollection();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.scenery);
      await tester.pumpAndSettle();
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final tag = find.ancestor(
        of: find.text(rule),
        matching: find.byType(PrintedPanel),
      );
      expect(tag, findsOneWidget);
      final r = tester.getRect(tag);
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(360));
      expect(
        tester.getRect(tag).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.text(Strings.sceneryPencilNote)).top + 4,
        ),
      );
    });
  });

  group('flipbook flick', () {
    FlickPainter? flick(WidgetTester tester) {
      for (final p in tester.widgetList<CustomPaint>(
        find.byType(CustomPaint),
      )) {
        if (p.foregroundPainter is FlickPainter) {
          return p.foregroundPainter! as FlickPainter;
        }
      }
      return null;
    }

    testWidgets('picking another scene riffles the page once', (tester) async {
      final store = await pumpScenery(
        tester,
        settings: const AppSettings(scenery: 'pencil-meadow-day'),
      );
      final plate = find.byWidgetPredicate(
        (w) => w is ScenePlate && !w.selected && !w.locked,
      );
      final id =
          (tester.widget<ScenePlate>(plate.first).key! as ValueKey).value
              as String;
      await tester.tap(plate.first);
      await tester.pump();
      expect(store.value.settings.scenery, id);
      await tester.pump();
      expect(flick(tester), isNotNull);
      await tester.pumpAndSettle();
      expect(flick(tester), isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('picking the chosen scene again does not riffle', (
      tester,
    ) async {
      await pumpScenery(
        tester,
        settings: const AppSettings(scenery: 'pencil-meadow-day'),
      );
      await tester.tap(
        find.byWidgetPredicate((w) => w is ScenePlate && w.selected),
      );
      await tester.pump();
      await tester.pump();
      expect(flick(tester), isNull);
    });
  });
}
