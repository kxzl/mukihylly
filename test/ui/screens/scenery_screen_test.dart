import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/logic/scene_pick.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/scene_scope.dart';
import 'package:mukihylly/ui/screens/scenery_screen.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';
import 'package:mukihylly/ui/screens/settings/setting_segments.dart';
import 'package:mukihylly/ui/screens/thanks_screen.dart';
import 'package:mukihylly/ui/widgets/scene_dim.dart';
import 'package:mukihylly/ui/screens/scenery/scene_plate.dart';

import '../../helpers/fake_catalog.dart';

Future<CollectionStore> pumpScenery(
  WidgetTester tester, {
  AppSettings settings = const AppSettings(),
  Random? random,
}) async {
  tester.view.physicalSize = const Size(800, 4000);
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

Iterable<SettingSegment> styleSegments(WidgetTester tester) =>
    tester.widgetList<SettingSegment>(find.byType(SettingSegment)).toList();

void main() {
  group('plates', () {
    testWidgets('every listed scene has one, and the random choice a mark', (
      tester,
    ) async {
      await pumpScenery(tester);

      expect(find.byType(ScenePlate), findsNWidgets(allScenes.length));
      for (final scene in allScenes) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey(scene.id)),
            matching: find.byType(PencilPhotoPlate),
          ),
          findsOneWidget,
          reason: scene.id,
        );
      }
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
          .map((e) => (e.widget as PencilRadioMark).selected);
      expect(marks.where((s) => s), hasLength(1));
      expect(marks.where((s) => !s), isNotEmpty);
    });

    testWidgets('the shuffle arrows and the lock hatch in ink, not '
        'red', (tester) async {
      await pumpScenery(
        tester,
        settings: const AppSettings(scenery: 'pencil-meadow-day'),
      );

      for (final glyph in [PencilGlyph.shuffle, PencilGlyph.lock]) {
        final icons = find.byWidgetPredicate(
          (w) => w is PencilIcon && w.glyph == glyph,
        );
        if (icons.evaluate().isEmpty) continue;
        final context = tester.element(icons.first);
        expect(
          context.appColors.cottage,
          tester.widget<PencilIcon>(icons.first).ink,
          reason: '$glyph',
        );
      }
      // Red is still the theme's red outside these marks.
      expect(
        tester.element(find.byType(SceneryScreen)).appColors.cottage,
        isNot(tester.element(find.byType(SceneryScreen)).appColors.ink),
      );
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

  group('cards', () {
    testWidgets('every scene is a tappable plate with its name on a tag', (
      tester,
    ) async {
      await pumpScenery(tester);

      for (final scene in allScenes) {
        final plate = find.byKey(ValueKey(scene.id));
        final tag = find.descendant(
          of: plate,
          matching: find.byWidgetPredicate(
            (w) => w is PencilTag && w.label == scene.title && !w.hanging,
          ),
        );
        expect(tag, findsOneWidget, reason: scene.id);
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
          matching: find.byType(PencilPhotoPlate),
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
      final tag = tester.widget<PencilTag>(
        find.descendant(
          of: treat,
          matching: find.byWidgetPredicate(
            (w) => w is PencilTag && w.label.contains('\n'),
          ),
        ),
      );
      final lines = tag.label.split('\n');
      expect(lines, hasLength(2));
      expect(lines[0], matches(RegExp(r'^\d+ of \d+ mugs$')));
      expect(lines[1], contains('left'));
      expect(tag.maxLines, 2);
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

      final locked = find.byKey(ValueKey(tipScenes.first.id));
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
      tester.view.physicalSize = const Size(360, 4000);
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
      // The group titles stay on their tags, inside the 360 dp page.
      for (final title in [Strings.sceneryPencilNote, Strings.sceneryInkNote]) {
        final tag = find.ancestor(
          of: find.text(title),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is TagPainter,
          ),
        );
        expect(tag, findsOneWidget, reason: title);
        expect(
          tester.getRect(tag).right,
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
    testWidgets('two groups by style, each title on a non-hanging tag', (
      tester,
    ) async {
      await pumpScenery(tester);

      for (final title in [Strings.sceneryPencilNote, Strings.sceneryInkNote]) {
        final tag = find.ancestor(
          of: find.text(title),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is TagPainter,
          ),
        );
        expect(tag, findsOneWidget, reason: title);
        expect(
          (tester.widget<CustomPaint>(tag).painter! as TagPainter).hanging,
          isFalse,
        );
        expect(
          tester
              .widget<PencilSectionTitle>(
                find.ancestor(
                  of: find.text(title),
                  matching: find.byType(PencilSectionTitle),
                ),
              )
              .onScene,
          isTrue,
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

  group('scenes that a tip unlocks', () {
    final locked = tipScenes.first;

    testWidgets('are listed greyed with a hint', (tester) async {
      await pumpScenery(tester);

      final tile = find.byKey(ValueKey(locked.id));
      expect(
        find.descendant(of: tile, matching: find.text(locked.title)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: tile,
          matching: find.text(Strings.sceneryLockedHint),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: pencil(PencilGlyph.lock)),
        findsOneWidget,
      );
      // Free scenes carry no hint.
      expect(find.text(Strings.sceneryLockedHint), findsOneWidget);
    });

    testWidgets('open Thanks on a tap and do not change the scene', (
      tester,
    ) async {
      final store = await pumpScenery(tester);

      await tester.tap(find.byKey(ValueKey(locked.id)));
      await tester.pumpAndSettle();

      expect(find.byType(ThanksScreen), findsOneWidget);
      expect(store.value.settings.scenery, AppSettings.randomScenery);
    });

    testWidgets('are picked like any scene once unlocked', (tester) async {
      final store = await pumpScenery(
        tester,
        settings: AppSettings(unlockedScenes: [locked.id]),
      );

      expect(find.text(Strings.sceneryLockedHint), findsNothing);
      await tester.tap(find.byKey(ValueKey(locked.id)));
      await tester.pumpAndSettle();

      expect(find.byType(ThanksScreen), findsNothing);
      expect(store.value.settings.scenery, locked.id);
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

    testWidgets('shows once, on a paper tag above the pencil group, while '
        'a plate is locked; the plates keep their lines', (tester) async {
      await pumpScenery(tester);

      expect(rule, 'Add 10 mugs or wait 14 days to unlock a scene');
      final tag = find.byWidgetPredicate(
        (w) => w is PencilTag && w.label == rule && !w.hanging,
      );
      expect(tag, findsOneWidget);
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
      expect(find.text(Strings.sceneryLockedMugs(0, 10)), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is PencilTag && w.label.startsWith('0 of 10 mugs'),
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

      expect(
        find.byWidgetPredicate((w) => w is PencilTag && w.label == rule),
        findsNothing,
      );
    });

    testWidgets('stays inside the page at text scale 2.0', (tester) async {
      tester.view.physicalSize = const Size(360, 4000);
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
      final tag = find.byWidgetPredicate(
        (w) => w is PencilTag && w.label == rule,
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
}
