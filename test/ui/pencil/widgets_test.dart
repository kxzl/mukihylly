// Kit widgets: semantics, tap targets, keyboard focus, press-and-lift timing
// and reduced motion.
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/bundled_fonts.dart';
import 'kit_helpers.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool reduced = false,
  bool dark = false,
}) => tester.pumpWidget(
  MaterialApp(
    theme: dark ? AppTheme.dark : AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

/// The lift of the first [PencilLiftChild] under [of], from its transform.
double _lift(WidgetTester tester, Finder of) {
  final t = find.descendant(of: of, matching: find.byType(Transform));
  if (t.evaluate().isEmpty) return 0;
  return -tester.widget<Transform>(t.first).transform.getTranslation().y;
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('gallery semantics: roles, labels and states', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpGallery(tester, dark: false);
    expect(
      tester.getSemantics(find.byType(PencilButton).first),
      matchesSemantics(
        label: 'Add',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.widgetWithText(PencilButton, 'Later')),
      matchesSemantics(label: 'Later', isButton: true, hasEnabledState: true),
    );
    expect(
      tester.getSemantics(find.widgetWithText(PencilChip, 'All')),
      matchesSemantics(
        label: 'All',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.byType(PencilSwitch).first),
      matchesSemantics(
        label: 'Sound',
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(
        find.byWidgetPredicate(
          (w) => w is PencilStickerButton && w.label == 'Settings',
        ),
      ),
      matchesSemantics(
        label: 'Settings',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    expect(find.bySemanticsLabel('Shelf'), findsWidgets);
    final title = tester.getSemantics(find.byType(PencilSignTitle));
    expect(title.label, 'Mukihylly');
    expect(title.flagsCollection.isHeader, isTrue);
    // The hint and the field are one node: a text field that says the hint.
    final field = tester.getSemantics(find.byType(TextField));
    expect(field.flagsCollection.isTextField, isTrue);
    expect(field.label, contains('Search by name'));
    handle.dispose();
  });

  testWidgets('every tap target is at least 44 dp', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpGallery(tester, dark: false);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('press lifts the button, release springs back within 300 ms', (
    tester,
  ) async {
    var taps = 0;
    await _pump(tester, PencilButton(label: 'Go', onPressed: () => taps++));
    final button = find.byType(PencilButton);
    final g = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(_lift(tester, button), closeTo(AppMotion.pressLift, 0.01));
    await g.up();
    expect(taps, 1, reason: 'the tap fires on release, not after the motion');
    final start = tester.binding.clock.now();
    await tester.pumpAndSettle(const Duration(milliseconds: 10));
    final took = tester.binding.clock.now().difference(start);
    expect(took.inMilliseconds, lessThan(300 - 90));
    expect(_lift(tester, button), 0);
  });

  testWidgets('reduced motion: nothing moves when pressed', (tester) async {
    await _pump(
      tester,
      PencilButton(label: 'Go', onPressed: () {}),
      reduced: true,
    );
    final button = find.byType(PencilButton);
    final g = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(_lift(tester, button), 0);
    await g.up();
    await tester.pump();
  });

  testWidgets('keyboard: Tab focuses a piece, Enter and Space press it', (
    tester,
  ) async {
    var taps = 0;
    await _pump(tester, PencilButton(label: 'Go', onPressed: () => taps++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(Focus.of(tester.element(find.text('Go'))).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(taps, 2);
  });

  testWidgets('a disabled button neither taps nor lifts', (tester) async {
    await _pump(tester, const PencilButton(label: 'Go', onPressed: null));
    final button = find.byType(PencilButton);
    final g = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(_lift(tester, button), 0);
    await g.up();
  });

  testWidgets('chip and switch report the new value', (tester) async {
    bool? chip;
    bool? sw;
    await _pump(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PencilChip(
            label: 'All',
            selected: false,
            onSelected: (v) => chip = v,
          ),
          PencilSwitch(
            value: true,
            semanticLabel: 'Sound',
            onChanged: (v) => sw = v,
          ),
        ],
      ),
    );
    await tester.tap(find.byType(PencilChip));
    await tester.tap(find.byType(PencilSwitch));
    await tester.pumpAndSettle();
    expect(chip, isTrue);
    expect(sw, isFalse);
  });

  testWidgets('the text field hint goes away with text and is a real field', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    String? typed;
    await _pump(
      tester,
      SizedBox(
        width: 300,
        child: PencilTextField(
          controller: controller,
          hint: 'Find',
          onChanged: (v) => typed = v,
        ),
      ),
    );
    expect(find.text('Find'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'rose');
    await tester.pump();
    expect(typed, 'rose');
    expect(find.text('Find'), findsNothing);
  });

  testWidgets('sticker, tag, badge, mug, plank and nav build in dark', (
    tester,
  ) async {
    int? nav;
    await _pump(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PencilStickerButton(
            glyph: PencilGlyph.settings,
            label: 'Settings',
            onPressed: () {},
          ),
          const PencilTag(label: 'Lantern'),
          const PencilBadge(label: 'x2'),
          const SizedBox(
            width: 100,
            height: 100,
            child: PencilMug(
              color: Color(0xFFB8473A),
              semanticLabel: 'Red mug',
            ),
          ),
          const SizedBox(width: 300, child: PencilPlank()),
          PencilNavStrip(
            items: const [
              PencilNavItem(PencilGlyph.mug, 'Shelf'),
              PencilNavItem(PencilGlyph.overview, 'Overview'),
            ],
            selected: 0,
            onSelected: (i) => nav = i,
          ),
        ],
      ),
      dark: true,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(nav, 1);
    expect(find.bySemanticsLabel('Red mug'), findsOneWidget);
  });

  testWidgets('a tilted card keeps its angle across rebuilds and scrolls', (
    tester,
  ) async {
    double angle() {
      final m = tester
          .widget<Transform>(
            find
                .descendant(
                  of: find.byType(PencilCard),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform;
      return math.atan2(m.entry(1, 0), m.entry(0, 0));
    }

    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    Widget list(double gap) => SizedBox(
      width: 200,
      height: 300,
      child: ListView(
        controller: scroll,
        children: [
          SizedBox(height: gap),
          const PencilCard(index: 3, child: Text('Hi')),
          const SizedBox(height: 600),
        ],
      ),
    );
    await _pump(tester, list(0));
    final first = angle();
    final expected = pencilTilt(
      3,
      PencilTokens.textCardTiltMin,
      PencilTokens.textCardTiltMax,
    );
    expect(first, closeTo(expected, 1e-9));
    expect(first.abs(), greaterThan(0));
    scroll.jumpTo(40);
    await tester.pump();
    expect(angle(), first, reason: 'after a scroll');
    await _pump(tester, list(20));
    expect(angle(), first, reason: 'after a rebuild with a new layout');
  });

  testWidgets('a press repaints only the pressed piece', (tester) async {
    final counter = _PaintCounter();
    await _pump(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(painter: counter, size: const Size(100, 20)),
          PencilButton(label: 'Go', onPressed: () {}),
        ],
      ),
    );
    final before = counter.paints;
    final g = await tester.startGesture(
      tester.getCenter(find.byType(PencilButton)),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(counter.paints, before);
  });

  testWidgets('a tappable card without a label fails in debug', (tester) async {
    expect(() => PencilCard(onTap: () {}), throwsAssertionError);
    expect(PencilCard(onTap: () {}, semanticLabel: 'Open'), isA<PencilCard>());
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('nav strip and field hold "Innstillinger" at text scale '
        '$scale', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(412, 914),
              textScaler: TextScaler.linear(scale),
            ),
            child: Scaffold(
              body: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 300,
                    child: PencilTextField(hint: 'Innstillinger'),
                  ),
                  PencilNavStrip(
                    items: const [
                      PencilNavItem(PencilGlyph.mug, 'Hylle'),
                      PencilNavItem(PencilGlyph.wishlistOutline, 'Mangler'),
                      PencilNavItem(PencilGlyph.overview, 'Oversikt'),
                      PencilNavItem(PencilGlyph.settings, 'Innstillinger'),
                    ],
                    selected: 3,
                    onSelected: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: 'no overflow');
      // Every nav label is drawn whole: its box holds its full text.
      for (final label in ['Hylle', 'Mangler', 'Oversikt', 'Innstillinger']) {
        final inNav = find.descendant(
          of: find.byType(PencilNavStrip),
          matching: find.text(label),
        );
        final text = tester.renderObject<RenderParagraph>(inNav);
        expect(text.didExceedMaxLines, isFalse, reason: label);
        final fit = find.ancestor(of: inNav, matching: find.byType(FittedBox));
        final slot = tester.getSize(fit.first);
        final shown = tester.getSize(inNav);
        expect(
          slot.width,
          greaterThanOrEqualTo(shown.width * _scaleOf(tester, fit) - 0.5),
          reason: '$label fits its slot',
        );
      }
      // The field grows with its text: the line is never cut.
      final field = tester.getSize(find.byType(PencilTextField));
      final hint = tester.getSize(find.text('Innstillinger').first);
      expect(field.height, greaterThanOrEqualTo(PencilTokens.fieldHeight));
      expect(field.height, greaterThanOrEqualTo(hint.height));
      final editable = tester.getSize(find.byType(EditableText));
      expect(field.height, greaterThanOrEqualTo(editable.height));
    });
  }
}

/// The scale a [FittedBox] applies to its child (1 when it does not shrink).
double _scaleOf(WidgetTester tester, Finder fit) {
  final box = tester.renderObject<RenderFittedBox>(fit.first);
  final child = box.child!;
  return box.size.width / child.size.width;
}

class _PaintCounter extends CustomPainter {
  int paints = 0;

  @override
  void paint(Canvas canvas, Size size) => paints++;

  @override
  bool shouldRepaint(_PaintCounter oldDelegate) => false;
}
