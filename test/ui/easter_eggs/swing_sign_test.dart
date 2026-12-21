import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';

import '../motion/motion_test_utils.dart';

Widget _page({bool reduced = false}) => motionApp(
  reduced: reduced,
  home: const Scaffold(
    body: Align(
      alignment: Alignment.topCenter,
      child: BookHeader(title: 'Mukihylly'),
    ),
  ),
);

/// How far the sign is turned about its strings right now, in radians.
double _angle(WidgetTester tester) {
  final transform = tester
      .widgetList<Transform>(
        find.descendant(
          of: find.byType(SwingSign),
          matching: find.byType(Transform),
        ),
      )
      .first;
  final m = transform.transform;
  return math.atan2(m.entry(1, 0), m.entry(0, 0));
}

Future<void> _tap(WidgetTester tester, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.tap(find.text('Mukihylly'));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  testWidgets('a tap swings the sign once and it comes to rest', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    expect(_angle(tester), 0);
    await _tap(tester);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_angle(tester).abs(), greaterThan(0.03));
    await tester.pump(SwingSign.swingTime);
    expect(_angle(tester), closeTo(0, 1e-9));
    expect(find.text('coffee'), findsNothing);
  });

  testWidgets('the swing is under 300 ms and the sign is not a button', (
    tester,
  ) async {
    expect(SwingSign.swingTime, lessThan(const Duration(milliseconds: 300)));
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_page());
    final sign = tester.getSemantics(find.byType(SwingSign));
    expect(sign.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    expect(find.bySemanticsLabel('Mukihylly'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('five taps in a row turn it over; it turns back by itself', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    await _tap(tester, 4);
    await tester.pump(SwingSign.swingTime);
    expect(find.text('coffee'), findsNothing);
    await _tap(tester);
    await tester.pump(SwingSign.flipTime);
    expect(find.text('coffee'), findsOneWidget);
    expect(
      find.text(Strings.signBack),
      findsNothing,
      reason: 'set word by word',
    );
    await tester.pump(SwingSign.backHold);
    await tester.pump(SwingSign.flipTime);
    expect(find.text('coffee'), findsNothing);
  });

  testWidgets('the next tap turns it back at once and starts the count anew', (
    tester,
  ) async {
    await tester.pumpWidget(_page());
    await _tap(tester, 5);
    await tester.pump(SwingSign.flipTime);
    expect(find.text('coffee'), findsOneWidget);
    await _tap(tester);
    await tester.pump(SwingSign.flipTime);
    expect(find.text('coffee'), findsNothing);
    // One tap is the first of a new row, not the sixth.
    await _tap(tester);
    await tester.pump(SwingSign.flipTime);
    expect(find.text('coffee'), findsNothing);
  });

  testWidgets('taps too far apart do not add up', (tester) async {
    await tester.pumpWidget(_page());
    await _tap(tester, 4);
    await tester.pump(SwingSign.tapWindow + const Duration(milliseconds: 100));
    await _tap(tester);
    await tester.pump(SwingSign.flipTime);
    expect(find.text('coffee'), findsNothing);
  });

  testWidgets('a tap on the Settings ribbon beside it does not count', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      motionApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: BookHeader(
              title: 'Mukihylly',
              ribbon: RibbonBookmark(
                label: 'Settings',
                onPressed: () => opened++,
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byType(RibbonBookmark));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(opened, 5);
    await tester.pump(SwingSign.flipTime);
    expect(find.text('coffee'), findsNothing);
    expect(_angle(tester), 0);
  });

  group('reduced motion', () {
    testWidgets('no swing; the back fades in for a moment and out again', (
      tester,
    ) async {
      await tester.pumpWidget(_page(reduced: true));
      await _tap(tester);
      await tester.pump(const Duration(milliseconds: 60));
      expect(_angle(tester), 0, reason: 'no swing');

      double backOpacity() => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text('coffee'),
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;

      await _tap(tester, 4);
      expect(backOpacity(), lessThan(1), reason: 'fading in');
      await tester.pump(const Duration(milliseconds: 200));
      expect(backOpacity(), 1);
      expect(_angle(tester), 0);
      await tester.pump(SwingSign.backHold);
      await tester.pump(const Duration(milliseconds: 200));
      expect(backOpacity(), 0);
    });
  });
}
