// The app on an unfolded phone and on a tablet, and what is kept when the
// phone is folded or unfolded while the app is open.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';
import 'package:mukihylly/ui/widgets/ghost_mug.dart';
import 'package:mukihylly/ui/widgets/mug_outline.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/wide_app.dart';

const _folded = Size(360, 880);
const _narrow = Size(344, 882);
const _unfolded = Size(673, 841);
const _tablets = [Size(800, 1280), Size(1280, 800), Size(960, 600)];

void main() {
  setUpAll(loadBundledFonts);

  void view(WidgetTester tester, Size size) => tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;

  Future<void> wait(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> fold(WidgetTester tester, Size size) async {
    view(tester, size);
    await wait(tester);
    expect(tester.takeException(), isNull);
  }

  Future<void> open(
    WidgetTester tester,
    Size size,
    String route, {
    int owned = 20,
    UiSize step = UiSize.normal,
  }) async {
    view(tester, size);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await wideApp(tester, owned: owned, size: step));
    await wait(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushReplacementNamed(route);
    await wait(tester);
  }

  /// Takes the photo, and lets its picture decode outside the test's clock.
  Future<void> shoot(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('shutter')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
    }
    await wait(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  }

  Future<void> openCamera(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('shelf-camera')));
    await wait(tester);
  }

  for (final size in _tablets) {
    testWidgets('$size: no button is wider than the printed column', (
      tester,
    ) async {
      for (final route in [
        AppRoutes.shelf,
        AppRoutes.missing,
        AppRoutes.find,
        AppRoutes.mug('m0'),
        AppRoutes.series(bigSeries),
        AppRoutes.safe,
      ]) {
        await open(tester, size, route);
        final buttons = find.byType(PencilButton);
        expect(buttons, findsWidgets, reason: route);
        for (final button in buttons.evaluate()) {
          expect(
            button.size!.width,
            lessThanOrEqualTo(640),
            reason: '$route: ${(button.widget as PencilButton).label}',
          );
        }
        await close(tester);
      }
    });

    testWidgets('$size: the camera shows its whole outline, and its list '
        'stands in the middle', (tester) async {
      await open(tester, size, AppRoutes.shelf);
      await openCamera(tester);
      final outline = tester.getRect(find.byType(MugOutline));
      expect((Offset.zero & size).expandToInclude(outline), Offset.zero & size);
      expect(
        outline.overlaps(tester.getRect(find.byKey(const ValueKey('shutter')))),
        isFalse,
      );
      await shoot(tester);
      final card = tester.getRect(find.byKey(const ValueKey('scan-sheet')));
      expect(card.width, lessThanOrEqualTo(520));
      expect(card.center.dx, moreOrLessEquals(size.width / 2, epsilon: 1));
      await close(tester);
    });
  }

  testWidgets('a wide stage leaves out the front strip of the scene, a phone '
      'keeps it', (tester) async {
    Future<void> scene() async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    // The harbour: a pier in the middle (1), the planks in front (3).
    final middle = find.byKey(const ValueKey('diorama-strip-1'));
    final front = find.byKey(const ValueKey('diorama-strip-3'));
    await open(tester, _folded, AppRoutes.safe);
    await scene();
    expect(middle, findsOneWidget);
    expect(front, findsOneWidget);
    await fold(tester, _unfolded);
    await scene();
    expect(middle, findsOneWidget);
    expect(front, findsNothing);
    await close(tester);
  });

  testWidgets('My mugs keeps its place when the phone is unfolded and folded', (
    tester,
  ) async {
    await open(tester, _folded, AppRoutes.shelf, owned: 60);
    // The place of the first mug under the pinned buttons, 0 to 1.
    double place() {
      final tops = [
        for (final row in tester.widgetList<ShelfRow>(find.byType(ShelfRow)))
          if (tester.getTopLeft(find.byWidget(row)).dy > 150) row,
      ];
      final row = tops.first;
      return row.row * row.columns / 60;
    }

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1900));
    await wait(tester);
    final before = place();
    expect(before, greaterThan(0.4));
    await fold(tester, _unfolded);
    expect(place(), moreOrLessEquals(before, epsilon: 0.12));
    await fold(tester, _folded);
    expect(place(), moreOrLessEquals(before, epsilon: 0.12));
    await close(tester);
  });

  // At Large the narrow cover screen gets the page for large text, and the
  // unfolded one does not: the two are laid out differently.
  for (final step in [UiSize.normal, UiSize.large]) {
    testWidgets('${step.name}: a word typed in Find is kept', (tester) async {
      await open(tester, _unfolded, AppRoutes.find, step: step);
      await tester.enterText(find.byType(EditableText), 'quiet');
      await wait(tester);
      for (final size in [_narrow, _unfolded]) {
        await fold(tester, size);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          'quiet',
        );
        expect(find.text(wideName(1)), findsNothing);
      }
      await close(tester);
    });

    testWidgets('${step.name}: the Wishlist filter of Missing is kept', (
      tester,
    ) async {
      await open(tester, _unfolded, AppRoutes.missing, step: step);
      await tester.tap(find.widgetWithText(PencilChip, Strings.filterWishlist));
      await wait(tester);
      for (final size in [_narrow, _unfolded]) {
        await fold(tester, size);
        expect(find.text(Strings.wishlistEmpty), findsOneWidget);
      }
      await close(tester);
    });
  }

  testWidgets('a note being written is kept', (tester) async {
    await open(tester, _folded, AppRoutes.mug('m4'));
    final note = find.descendant(
      of: find.byKey(const ValueKey('note-m4')),
      matching: find.byType(EditableText),
    );
    await tester.scrollUntilVisible(
      note,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(note, 'From the harbour');
    await fold(tester, _unfolded);
    await fold(tester, _folded);
    expect(
      tester.widget<EditableText>(note).controller.text,
      'From the harbour',
    );
    await close(tester);
  });

  testWidgets('an open question stays, whole', (tester) async {
    // One mug: the ghost mug stands beside it, on the first screen.
    await open(tester, _folded, AppRoutes.shelf, owned: 1);
    await tester.tap(find.byType(GhostMug));
    await wait(tester);
    for (final size in [_unfolded, _narrow]) {
      await fold(tester, size);
      final card = tester.getRect(find.byKey(const ValueKey('add-camera')));
      expect((Offset.zero & size).expandToInclude(card), Offset.zero & size);
    }
    await close(tester);
  });

  testWidgets('the camera stays open, and its list of likely mugs stays', (
    tester,
  ) async {
    final camera = WideCamera(null);
    view(tester, _folded);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await wideApp(tester, camera: camera));
    await wait(tester);
    await openCamera(tester);
    expect(camera.opens, 1);
    final told = camera.turns;
    // The camera is told, so that the picture can turn with the screen.
    await fold(tester, _unfolded);
    expect((camera.opens, camera.disposes), (1, 0));
    expect(camera.turns, greaterThan(told));
    await shoot(tester);
    expect(find.byKey(const ValueKey('scan-sheet')), findsOneWidget);
    await fold(tester, _folded);
    expect(find.byKey(const ValueKey('scan-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('scan-own')), findsOneWidget);
    expect((camera.opens, camera.shots), (1, 1));
    await close(tester);
  });
}
