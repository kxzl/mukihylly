// One look, one meaning (owner, 2026-12-23): what each piece of paper on a page
// of the book tells the user.
import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/pencil/pencil_painters.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/overview_counts.dart';
import 'package:mukihylly/ui/screens/settings/note_row.dart';
import 'package:mukihylly/ui/screens/settings/printed_panel.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

Future<void> _pump(WidgetTester tester, Widget child, {bool still = false}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
            body: Center(
              child: RepaintBoundary(key: _shot, child: child),
            ),
          ),
        ),
      ),
    );

final GlobalKey _shot = GlobalKey();

TagButtonPainter _tag(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<TagButtonPainter>()
    .single;

Future<List<int>> _pixels(WidgetTester tester) async {
  final box =
      _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await box.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return data!.buffer.asUint8List().toList();
  }))!;
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('a button is the main action, another action or off', (
    tester,
  ) async {
    for (final (primary, on, look) in [
      (true, true, TagLook.main),
      (false, true, TagLook.other),
      (true, false, TagLook.off),
      (false, false, TagLook.off),
    ]) {
      await _pump(
        tester,
        PencilButton(
          label: 'Save',
          primary: primary,
          onPressed: on ? () {} : null,
        ),
      );
      expect(_tag(tester).look, look);
      expect(
        tester.getSize(find.byType(PencilButton)).height,
        greaterThanOrEqualTo(56),
      );
    }
  });

  testWidgets('a choice is taken (check mark), not taken or off', (
    tester,
  ) async {
    for (final (selected, on, look) in [
      (true, true, TagLook.chosen),
      (false, true, TagLook.option),
      (true, false, TagLook.off),
      (false, false, TagLook.off),
    ]) {
      await _pump(
        tester,
        PencilChip(
          label: 'Light',
          selected: selected,
          onSelected: on ? (_) {} : null,
        ),
      );
      expect(_tag(tester).look, look);
      expect(
        find.byType(PencilRadioMark),
        selected ? findsOneWidget : findsNothing,
      );
      expect(
        tester.getSize(find.byType(PencilChip)).height,
        greaterThanOrEqualTo(48),
      );
    }
  });

  test('only what can be pulled has a shadow under it', () {
    for (final style in [PencilStyle.light, PencilStyle.dark]) {
      for (final look in TagLook.values) {
        final pull = switch (look) {
          TagLook.main || TagLook.other || TagLook.option => true,
          TagLook.off || TagLook.chosen => false,
        };
        expect(
          TagButtonPainter(style, look: look).sliverOffset,
          pull ? PencilPopUp.tagShadow : isNull,
          reason: look.name,
        );
      }
    }
  });

  testWidgets('the tag of a button has a notch at its end; a press shows, also '
      'with reduced motion', (tester) async {
    const box = Rect.fromLTWH(8, 2, 200, 50);
    final path = TagButtonPainter.tab(box);
    expect(path.contains(Offset(box.right - 2, box.center.dy)), isFalse);
    expect(path.contains(Offset(box.left + 2, box.center.dy)), isTrue);

    for (final still in [false, true]) {
      await _pump(
        tester,
        PencilButton(label: 'Save', onPressed: () {}),
        still: still,
      );
      final rest = await _pixels(tester);
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(PencilButton)),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 300));
      expect(await _pixels(tester), isNot(rest), reason: 'reduced: $still');
      await finger.up();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('information is flat: no painter draws a line round it', (
    tester,
  ) async {
    for (final tint in [null, ...PencilTint.values]) {
      await _pump(tester, PrintedPanel(tint: tint, child: const Text('Hello')));
      expect(
        find.descendant(
          of: find.byType(PrintedPanel),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
    }
    final label = TagPainter(PencilStyle.light, hanging: false);
    expect(label.sliverOffset, isNull);
  });

  testWidgets('a row that opens a page has an arrow; one that does not has '
      'none', (tester) async {
    final arrow = find.byWidgetPredicate(
      (w) => w is PencilIcon && w.glyph == PencilGlyph.forward,
    );
    await _pump(tester, NoteRow(title: 'Look', onTap: () {}));
    expect(arrow, findsOneWidget);
    await _pump(tester, const NoteRow(title: 'Space used', state: '3 MB'));
    expect(arrow, findsNothing);
  });

  test('dashed means missing or empty: nothing else draws dashes', () {
    final dashed = {
      for (final f in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') &&
            f.readAsStringSync().contains('paintDashes('))
          f.path,
    };
    expect(dashed, {
      'lib/ui/pencil/pencil_painters.dart',
      'lib/ui/widgets/missing_mug.dart',
      'lib/ui/widgets/ghost_mug.dart',
    });
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('My mugs at 360 wide, Normal: the two buttons read whole, '
        'in English and Finnish on one line: $language', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(() => L10n.setLanguage('en'));
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(
            settings: AppSettings(language: language),
            entries: {
              'vd-1991-lantern': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12),
              ),
            },
          ),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.shelf);
      await tester.pumpAndSettle();
      for (final key in ['shelf-add', 'shelf-find']) {
        final label = tester.renderObject<RenderParagraph>(
          find
              .descendant(
                of: find.byKey(ValueKey(key)),
                matching: find.byType(RichText),
              )
              .last,
        );
        final lines = label
            .getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: label.text.toPlainText().length,
              ),
            )
            .map((b) => b.top.round())
            .toSet();
        final words = label.text.toPlainText();
        // "Legg til et krus" and "Lägg till en mugg" are too long for one.
        expect(
          lines.length,
          lessThanOrEqualTo(language == 'en' || language == 'fi' ? 1 : 2),
          reason: words,
        );
        expect(label.didExceedMaxLines, isFalse, reason: words);
      }
    });
  }

  // The largest text on the smallest phone: every word of a button, a choice
  // and a line of Overview is whole.
  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('320 wide, Extra large, font 2: nothing is cut: $language', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 4000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(() => L10n.setLanguage('en'));
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(
            settings: AppSettings(
              language: language,
              uiSize: UiSize.extraLarge,
            ),
            entries: {
              'vd-1991-lantern': CollectionEntry(
                mark: Mark.owned,
                added: DateTime(2026, 12),
              ),
            },
          ),
        ),
      );
      var seen = 0;
      for (final route in [
        AppRoutes.shelf,
        AppRoutes.missing,
        AppRoutes.overview,
        AppRoutes.settings,
        AppRoutes.look,
        AppRoutes.safe,
        AppRoutes.pictures,
      ]) {
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(route);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: route);
        for (final type in [PencilButton, PencilChip, OverviewCounts]) {
          final texts = find.descendant(
            of: find.byType(type),
            matching: find.byType(RichText),
          );
          for (final p in tester.renderObjectList<RenderParagraph>(texts)) {
            final words = p.text.toPlainText();
            seen++;
            expect(p.didExceedMaxLines, isFalse, reason: '$route: $words');
            expect(
              p.getMinIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(p.size.width + 1),
              reason: '$route: a word breaks in "$words"',
            );
          }
        }
      }
      expect(seen, greaterThan(20));
    });
  }
}
