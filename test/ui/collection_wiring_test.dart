// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_motion.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';

import '../helpers/fake_catalog.dart';

Future<void> pumpApp(
  WidgetTester tester,
  CollectionStore store, {
  bool systemReducesMotion = false,
  bool iosReduceMotion = false,
}) async {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        disableAnimations: systemReducesMotion,
        reduceMotion: iosReduceMotion,
      );
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: store,
    ),
  );
}

MaterialApp materialApp(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp));

bool reduced(WidgetTester tester) =>
    AppMotion.of(tester.element(find.byType(HomeScreen))).reduced;

void main() {
  testWidgets('themeMode follows the theme setting, live', (tester) async {
    final store = fakeCollection();
    await pumpApp(tester, store);
    expect(materialApp(tester).themeMode, ThemeMode.system);

    store.value = CollectionState(
      settings: const AppSettings(theme: ThemeSetting.dark),
      loaded: true,
    );
    await tester.pump();
    expect(materialApp(tester).themeMode, ThemeMode.dark);
    // The theme change fades in.
    await tester.pump(const Duration(seconds: 1));
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).brightness,
      Brightness.dark,
    );

    store.value = CollectionState(
      settings: const AppSettings(theme: ThemeSetting.light),
      loaded: true,
    );
    await tester.pump();
    expect(materialApp(tester).themeMode, ThemeMode.light);
  });

  testWidgets('motion reduced forces reduced motion, full forces it off', (
    tester,
  ) async {
    final store = fakeCollection();
    await pumpApp(tester, store);
    expect(reduced(tester), isFalse);

    store.value = CollectionState(
      settings: const AppSettings(motion: MotionSetting.reduced),
      loaded: true,
    );
    await tester.pump();
    expect(reduced(tester), isTrue);

    store.value = CollectionState(
      settings: const AppSettings(motion: MotionSetting.system),
      loaded: true,
    );
    await tester.pump();
    expect(reduced(tester), isFalse);
  });

  testWidgets('system motion follows the phone; full ignores it', (
    tester,
  ) async {
    final store = fakeCollection();
    await pumpApp(tester, store, systemReducesMotion: true);
    expect(reduced(tester), isTrue);

    store.value = CollectionState(
      settings: const AppSettings(motion: MotionSetting.full),
      loaded: true,
    );
    await tester.pump();
    expect(reduced(tester), isFalse);
  });

  testWidgets(
    'iOS Reduce Motion alone: system reduces, full wins, reduced reduces',
    (tester) async {
      final store = fakeCollection();
      await pumpApp(tester, store, iosReduceMotion: true);
      final media = MediaQuery.of(tester.element(find.byType(HomeScreen)));
      expect(media.reduceMotion, isTrue);
      expect(reduced(tester), isTrue);

      for (final (setting, expected) in [
        (MotionSetting.full, false),
        (MotionSetting.reduced, true),
        (MotionSetting.system, true),
      ]) {
        store.value = CollectionState(
          settings: AppSettings(motion: setting),
          loaded: true,
        );
        await tester.pump();
        expect(reduced(tester), expected, reason: '$setting');
      }
    },
  );

  testWidgets('system motion is full when neither flag is set', (tester) async {
    await pumpApp(tester, fakeCollection());
    expect(reduced(tester), isFalse);
  });

  testWidgets('a screen reads state and the store through the scope', (
    tester,
  ) async {
    final store = fakeCollection(
      entries: {
        'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 8)),
      },
    );
    late BuildContext inner;
    var builds = 0;
    await tester.pumpWidget(
      CollectionScope(
        store: store,
        child: Builder(
          builder: (context) {
            inner = context;
            builds++;
            return Text(
              CollectionScope.of(context).isOwned('a') ? 'owned' : 'not owned',
              textDirection: TextDirection.ltr,
            );
          },
        ),
      ),
    );
    expect(find.text('owned'), findsOneWidget);
    expect(CollectionScope.storeOf(inner), same(store));
    // Reading the store does not subscribe: only of() does.
    final before = builds;
    store.value = const CollectionState(loaded: true);
    await tester.pump();
    expect(find.text('not owned'), findsOneWidget);
    expect(builds, before + 1);
  });
}
