// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/glyph_warm_up.dart';

import '../helpers/bundled_fonts.dart';

Widget app({Widget body = const Text('page')}) => MaterialApp(
  theme: AppTheme.light,
  builder: (context, child) => GlyphWarmUp(child: child!),
  home: Scaffold(body: body),
);

Finder get warmLines => find.text(GlyphWarmUp.glyphs);

/// Pumps to the frame that shows the warm-up. The first check of the timer
/// still sees the frame the test harness has scheduled, so it takes two.
Future<void> warmFrame(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUpAll(loadBundledFonts);

  const idle = Duration(milliseconds: 500);

  testWidgets('nothing is drawn on the first frame', (tester) async {
    await tester.pumpWidget(app());
    expect(warmLines, findsNothing);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('one frame of faint text once the app is idle, then gone', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await warmFrame(tester);
    // One line per text style of the theme, all but invisible.
    expect(warmLines, findsAtLeastNWidgets(8));
    for (final line in tester.widgetList<Text>(warmLines)) {
      expect(line.style?.color?.a, closeTo(1 / 255, 0.001));
    }
    expect(find.text(GlyphWarmUp.digits), findsAtLeastNWidgets(1));

    await tester.pump(); // the next frame
    expect(warmLines, findsNothing);
    expect(find.text('page'), findsOneWidget);

    // It is a one-off: no second round.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(warmLines, findsNothing);
  });

  testWidgets('it takes no touches and no screen reader focus', (tester) async {
    await tester.pumpWidget(app());
    await warmFrame(tester);
    final line = warmLines.first;
    expect(
      find.ancestor(of: line, matching: find.byType(IgnorePointer)),
      findsWidgets,
    );
    expect(
      find.ancestor(of: line, matching: find.byType(ExcludeSemantics)),
      findsWidgets,
    );
  });

  testWidgets('it waits while something animates', (tester) async {
    await tester.pumpWidget(app(body: const CircularProgressIndicator()));
    for (var i = 0; i < 20; i++) {
      await tester.pump(idle);
      expect(warmLines, findsNothing, reason: 'frame $i');
    }
    // The spinner goes: the next idle check draws the warm-up.
    await tester.pumpWidget(app());
    await warmFrame(tester);
    expect(warmLines, findsAtLeastNWidgets(8));
  });

  testWidgets('the warm-up changes no pixel of the page layout', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final before = tester.getRect(find.text('page'));
    await warmFrame(tester);
    expect(tester.getRect(find.text('page')), before);
  });

  testWidgets('it warms both bundled fonts, every Nunito weight of the theme', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await warmFrame(tester);
    final styles = [
      for (final line in tester.widgetList<Text>(warmLines)) line.style!,
    ];
    final families = styles.map((s) => s.fontFamily).toSet();
    expect(families, {AppFonts.hand, AppFonts.body});
    final nunitoWeights = {
      for (final s in styles)
        if (s.fontFamily == AppFonts.body) s.fontWeight,
    };
    expect(
      nunitoWeights,
      containsAll([
        AppFontWeights.body,
        AppFontWeights.label,
        AppFontWeights.title,
      ]),
    );
    // The big numbers are drawn too, in Patrick Hand.
    final digits = tester.widgetList<Text>(find.text(GlyphWarmUp.digits));
    expect(digits.map((t) => t.style!.fontFamily), everyElement(AppFonts.hand));
  });

  testWidgets('what is below it is not built anew around the warm-up', (
    tester,
  ) async {
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => GlyphWarmUp(
          child: _Probe(onInit: () => builds++, child: child!),
        ),
        home: const Scaffold(body: Text('page')),
      ),
    );
    await warmFrame(tester);
    expect(warmLines, findsAtLeastNWidgets(8));
    await tester.pump();
    expect(warmLines, findsNothing);
    expect(builds, 1);
  });
}

class _Probe extends StatefulWidget {
  const _Probe({required this.onInit, required this.child});

  final VoidCallback onInit;
  final Widget child;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
