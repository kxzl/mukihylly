// Settings answer back: a small slip after a bigger size or reduced motion.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/settings/setting_row.dart';
import 'package:mukihylly/ui/screens/settings/setting_segments.dart';

import '../../helpers/fake_catalog.dart';

Finder _pill(String row, String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is SettingRow && w.title == row),
  matching: find.widgetWithText(SettingSegment, label),
);

Future<void> _open(
  WidgetTester tester,
  AppSettings settings, [
  String route = AppRoutes.settings,
]) async {
  tester.view
    ..physicalSize = const Size(800, 4000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: fakeCollection(settings: settings),
    ),
  );
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String row, String label) async {
  await tester.tap(_pill(row, label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(seconds: 3));
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a bigger text size is answered with "Ah. Much better."', (
    tester,
  ) async {
    await _open(tester, const AppSettings());
    await _pick(tester, Strings.uiSizeTitle, Strings.uiSizeExtraLarge);
    expect(find.text(Strings.answerBigText), findsOneWidget);
    await _drain(tester);
    expect(find.text(Strings.answerBigText), findsNothing);
  });

  testWidgets('so is Large, but going back to Normal is not answered', (
    tester,
  ) async {
    await _open(tester, const AppSettings());
    await _pick(tester, Strings.uiSizeTitle, Strings.uiSizeLarge);
    expect(find.text(Strings.answerBigText), findsOneWidget);
    await _drain(tester);
    await _pick(tester, Strings.uiSizeTitle, Strings.uiSizeNormal);
    expect(find.text(Strings.answerBigText), findsNothing);
    await _drain(tester);
  });

  testWidgets('reduced motion is answered with "We will sit still."', (
    tester,
  ) async {
    await _open(tester, const AppSettings(), AppRoutes.look);
    await _pick(tester, Strings.motionTitle, Strings.motionReduced);
    expect(find.text(Strings.answerStill), findsOneWidget);
    await _drain(tester);
    // Choosing the other motion options says nothing.
    await _pick(tester, Strings.motionTitle, Strings.motionFull);
    expect(find.text(Strings.answerStill), findsNothing);
    await _drain(tester);
  });

  testWidgets('other settings are not answered', (tester) async {
    await _open(tester, const AppSettings(), AppRoutes.look);
    await _pick(tester, Strings.themeTitle, Strings.themeDark);
    expect(find.text(Strings.answerBigText), findsNothing);
    expect(find.text(Strings.answerStill), findsNothing);
    await _drain(tester);
  });

  testWidgets('the slip changes no setting but the one that was picked', (
    tester,
  ) async {
    final store = fakeCollection();
    tester.view
      ..physicalSize = const Size(800, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.settings);
    await tester.pumpAndSettle();
    await _pick(tester, Strings.uiSizeTitle, Strings.uiSizeExtraLarge);
    expect(store.value.settings, const AppSettings(uiSize: UiSize.extraLarge));
    await _drain(tester);
  });
}
