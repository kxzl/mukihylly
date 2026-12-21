// The sticker that peels: a tap on the tab that is already chosen.
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';

import '../../helpers/fake_catalog.dart';

Future<void> _open(
  WidgetTester tester, {
  bool reduced = false,
  UiSize size = UiSize.normal,
}) async {
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: fakeCollection(
        settings: AppSettings(
          uiSize: size,
          motion: reduced ? MotionSetting.reduced : MotionSetting.system,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _icon(String label) => find.byKey(ValueKey('tab-icon-$label'));

/// The transforms inside the tab's icon, outermost first.
List<Matrix4> _transforms(WidgetTester tester, String label) => [
  for (final t in tester.widgetList<Transform>(
    find.descendant(of: _icon(label), matching: find.byType(Transform)),
  ))
    t.transform,
];

/// How far the sticker is turned and lifted right now.
({double angle, double lift}) _pose(WidgetTester tester, String label) {
  var angle = 0.0;
  var lift = 0.0;
  for (final m in _transforms(tester, label)) {
    if (m.entry(1, 3).abs() > 1e-6) lift = m.entry(1, 3);
    final a = math.atan2(m.entry(1, 0), m.entry(0, 0));
    if (a.abs() > 1e-6) angle = a;
  }
  return (angle: angle, lift: lift);
}

Future<void> _tapShelf(WidgetTester tester, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.tap(find.text(Strings.tabShelf));
    await tester.pump(const Duration(milliseconds: 30));
  }
}

void main() {
  testWidgets('a tap on the chosen tab wobbles the sticker and it settles', (
    tester,
  ) async {
    await _open(tester);
    expect(_pose(tester, Strings.tabShelf).angle, 0);
    await _tapShelf(tester);
    await tester.pump(const Duration(milliseconds: 40));
    expect(_pose(tester, Strings.tabShelf).angle.abs(), greaterThan(0.1));
    await tester.pump(TabPeel.wobble);
    expect(_pose(tester, Strings.tabShelf).angle.abs(), lessThan(1e-6));
    expect(find.byType(BookTabs), findsWidgets, reason: 'still on the page');
  });

  testWidgets('it never turns the page or reloads it', (tester) async {
    await _open(tester);
    final before = tester.widget<Scrollable>(find.byType(Scrollable).first);
    await _tapShelf(tester, 3);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Scrollable>(find.byType(Scrollable).first),
      same(before),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on another tab does not wobble that tab first', (
    tester,
  ) async {
    await _open(tester);
    await tester.tap(find.text(Strings.tabMissing));
    await tester.pump(const Duration(milliseconds: 40));
    expect(_pose(tester, Strings.tabMissing).angle, 0);
    await tester.pumpAndSettle();
  });

  testWidgets('five quick taps peel it off for a beat and press it back', (
    tester,
  ) async {
    await _open(tester);
    await _tapShelf(tester, 5);
    await tester.pump(TabPeel.off);
    await tester.pump(const Duration(milliseconds: 100));
    final peeled = _pose(tester, Strings.tabShelf);
    expect(peeled.lift, lessThan(-8), reason: 'lifted');
    await tester.pump(TabPeel.hold + TabPeel.back);
    await tester.pump(TabPeel.back);
    final back = _pose(tester, Strings.tabShelf);
    expect(back.lift.abs(), lessThan(1e-6));
    expect(back.angle.abs(), lessThan(1e-6));
  });

  testWidgets('four taps, a pause, one more: no peel', (tester) async {
    await _open(tester);
    await _tapShelf(tester, 4);
    await tester.pump(TabPeel.window + const Duration(milliseconds: 100));
    await _tapShelf(tester);
    await tester.pump(TabPeel.off);
    expect(_pose(tester, Strings.tabShelf).lift.abs(), lessThan(1e-6));
    await tester.pumpAndSettle();
  });

  for (final size in UiSize.values) {
    testWidgets('five taps peel and settle at ${size.name} size', (
      tester,
    ) async {
      await _open(tester, size: size);
      await _tapShelf(tester, 5);
      await tester.pump(TabPeel.off);
      expect(_pose(tester, Strings.tabShelf).lift, lessThan(-8));
      await tester.pump(TabPeel.hold + TabPeel.back);
      await tester.pump(TabPeel.back);
      expect(_pose(tester, Strings.tabShelf).lift.abs(), lessThan(1e-6));
      expect(tester.takeException(), isNull);
    });
  }

  test('every motion is under 300 ms', () {
    for (final d in [TabPeel.wobble, TabPeel.off, TabPeel.back]) {
      expect(d, lessThan(const Duration(milliseconds: 300)));
    }
  });

  testWidgets('reduced motion: no wobble and no lift, only a 150 ms dim', (
    tester,
  ) async {
    await _open(tester, reduced: true);
    await _tapShelf(tester);
    await tester.pump(const Duration(milliseconds: 40));
    expect(_pose(tester, Strings.tabShelf).angle, 0);
    final dim = tester
        .widgetList<FadeTransition>(
          find.descendant(
            of: _icon(Strings.tabShelf),
            matching: find.byType(FadeTransition),
          ),
        )
        .first
        .opacity
        .value;
    expect(dim, lessThan(1));
    await tester.pump(const Duration(milliseconds: 200));
    final back = tester
        .widgetList<FadeTransition>(
          find.descendant(
            of: _icon(Strings.tabShelf),
            matching: find.byType(FadeTransition),
          ),
        )
        .first
        .opacity
        .value;
    expect(back, closeTo(1, 1e-6));
    await _tapShelf(tester, 4);
    await tester.pump(const Duration(milliseconds: 200));
    expect(_pose(tester, Strings.tabShelf).lift, 0, reason: 'no peel either');
  });
}
