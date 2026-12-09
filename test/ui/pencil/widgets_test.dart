// Kit widgets: semantics, tap targets, keyboard focus, press-and-lift timing
// and reduced motion.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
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
    expect(title.label, 'Shelf');
    expect(title.flagsCollection.isHeader, isTrue);
    // The hint and the field are one node: a text field that says the hint.
    final field = tester.getSemantics(find.byType(TextField));
    expect(field.flagsCollection.isTextField, isTrue);
    expect(field.label, contains('Search mugs'));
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
          PencilSwitch(value: true, onChanged: (v) => sw = v),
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

  testWidgets('a tilted card stays put: the same index gives the same angle', (
    tester,
  ) async {
    expect(pencilTilt(7, 0.6, 1.2), pencilTilt(7, 0.6, 1.2));
    await _pump(
      tester,
      const SizedBox(
        width: 200,
        child: PencilCard(index: 3, child: Text('Hi')),
      ),
    );
    final angle = tester
        .widget<Transform>(find.byType(Transform).first)
        .transform;
    expect(angle.getMaxScaleOnAxis(), closeTo(1, 1e-6));
  });
}
