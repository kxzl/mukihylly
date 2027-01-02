import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/widgets/ghost_mug.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fixture_catalog.dart';

CollectionEntry entry(Mark mark, {int duplicates = 0, num? value}) =>
    CollectionEntry(
      mark: mark,
      added: DateTime(2026, 12, 1),
      duplicates: duplicates,
      value: value,
    );

Future<CollectionStore> pumpFind(
  WidgetTester tester, {
  Map<String, CollectionEntry> entries = const {},
  int extra = 0,
  String route = AppRoutes.find,
  String language = 'en',
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = fakeCollection(
    entries: entries,
    settings: AppSettings(language: language),
  );
  addTearDown(store.dispose);
  L10n.setLanguage(language);
  addTearDown(() => L10n.setLanguage('en'));
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog(extra: extra)),
      collection: store,
    ),
  );
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
  await tester.pumpAndSettle();
  return store;
}

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.pumpAndSettle();
}

Finder key(String value) => find.byKey(ValueKey(value));

Future<void> press(WidgetTester tester, String name) async {
  await tester.tap(key(name));
  await tester.pumpAndSettle();
  // Longer than a double tap: the next tap is a new one.
  await tester.pump(kDoubleTapTimeout);
}

/// A small phone in [lang] with the system text at [text].
void smallPhone(WidgetTester tester, CollectionStore store, double text) {
  tester.view.physicalSize = const Size(360, 640);
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// A tap, then a second one in the same place while the row settles.
Future<void> doubleTap(WidgetTester tester, Offset at) async {
  await tester.tapAt(at);
  await tester.pump(const Duration(milliseconds: 150));
  await tester.tapAt(at);
  await tester.pumpAndSettle();
  await tester.pump(kDoubleTapTimeout);
}

void main() {
  testWidgets('before typing it lists every mug with the answer', (
    tester,
  ) async {
    await pumpFind(
      tester,
      entries: {
        'alpha': entry(Mark.owned),
        'beta': entry(Mark.owned, duplicates: 2),
        'gamma': entry(Mark.wishlist),
      },
    );

    expect(find.text(Strings.mugCount(4)), findsOneWidget);
    expect(find.text(Strings.youHaveIt), findsOneWidget);
    expect(find.text(Strings.youHaveCount(3)), findsOneWidget);
    expect(find.text(Strings.youDoNotHaveIt), findsNWidgets(2));
    expect(find.text(Strings.onYourWishlist), findsOneWidget);
    // An owned mug has no buttons; a wished one only "I have it".
    expect(key('have-alpha'), findsNothing);
    expect(key('have-gamma'), findsOneWidget);
    expect(key('want-gamma'), findsNothing);
    expect(key('want-delta'), findsOneWidget);
    expect(find.text(Strings.findClear), findsNothing);
  });

  testWidgets('"I have it" keeps the page and Undo takes it back', (
    tester,
  ) async {
    final store = await pumpFind(tester);
    await type(tester, 'delta');

    await tester.tap(key('have-delta'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('delta'), Mark.owned);
    expect(find.byType(FindScreen), findsOneWidget);
    expect(find.text(Strings.youHaveIt), findsOneWidget);

    // Undo does not time out.
    await tester.pump(const Duration(minutes: 1));
    await tester.tap(key('undo-delta'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('delta'), isNull);
    expect(find.text(Strings.youDoNotHaveIt), findsOneWidget);
  });

  testWidgets('Undo of "I have it" on a wished mug keeps what it had', (
    tester,
  ) async {
    final wished = entry(Mark.wishlist, value: 20);
    final store = await pumpFind(tester, entries: {'delta': wished});
    await press(tester, 'have-delta');
    await press(tester, 'undo-delta');
    expect(store.value.entryOf('delta'), wished);
  });

  testWidgets('Undo goes when the mug is changed elsewhere', (tester) async {
    final store = await pumpFind(tester);
    await tester.tap(key('want-delta'));
    await tester.pumpAndSettle();
    expect(store.value.markOf('delta'), Mark.wishlist);
    expect(key('undo-delta'), findsOneWidget);

    store.setNote('delta', 'from the mug page');
    await tester.pumpAndSettle();
    expect(key('undo-delta'), findsNothing);
  });

  testWidgets('a row opens the mug and Back returns to the same search', (
    tester,
  ) async {
    await pumpFind(tester);
    await type(tester, 'gamma');
    await tester.tap(find.text('Gamma Mug'));
    await tester.pumpAndSettle();
    expect(find.byType(MugDetailScreen), findsOneWidget);

    AppRoutes.back(tester.element(find.byType(MugDetailScreen)));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'gamma',
    );
    expect(find.text(Strings.mugCount(1)), findsOneWidget);
  });

  testWidgets('no match says so, shows close names and a way back', (
    tester,
  ) async {
    await pumpFind(tester);
    await type(tester, 'gama');
    expect(find.text(Strings.noSuchMug), findsOneWidget);
    expect(find.text(Strings.closeNames), findsOneWidget);
    expect(find.text('Gamma Mug'), findsOneWidget);
    // No scanner here, so no camera button.
    expect(key('find-camera'), findsNothing);

    await tester.tap(key('find-all'));
    await tester.pumpAndSettle();
    expect(find.text(Strings.mugCount(4)), findsOneWidget);
  });

  testWidgets('Clear is a word and empties the field', (tester) async {
    await pumpFind(tester);
    await type(tester, 'alpha');
    await tester.tap(find.text(Strings.findClear));
    await tester.pumpAndSettle();
    expect(find.text(Strings.mugCount(4)), findsOneWidget);
  });

  testWidgets('each row says the answer to a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpFind(tester, entries: {'alpha': entry(Mark.owned)});
    expect(
      find.bySemanticsLabel(
        'Alpha Mug, ${Strings.mugMeta(2001, 'Brook')}, ${Strings.youHaveIt}',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('builds only the rows on screen with a large catalog', (
    tester,
  ) async {
    await pumpFind(tester, extra: 500);
    expect(find.byKey(const ValueKey('find-extra-499')), findsNothing);
    expect(find.text(Strings.youDoNotHaveIt).evaluate().length, lessThan(40));
  });

  testWidgets('Undo keeps a note written on the mug page in between', (
    tester,
  ) async {
    final store = await pumpFind(tester);
    await press(tester, 'want-delta');
    store.setNote('delta', 'for mum');
    await tester.pumpAndSettle();
    final wished = store.value.entryOf('delta');

    await press(tester, 'have-delta');
    await press(tester, 'undo-delta');
    expect(store.value.entryOf('delta'), wished);
    expect(store.value.entryOf('delta')?.note, 'for mum');
  });

  testWidgets('Undo keeps worth, copies, note and photo added in between', (
    tester,
  ) async {
    final store = await pumpFind(tester);
    await press(tester, 'want-delta');
    store
      ..mark('delta', Mark.owned)
      ..setValue('delta', 50)
      ..setDuplicates('delta', 2)
      ..setNote('delta', 'precious')
      ..setPhoto('delta', 'photos/delta.webp', at: 1766000000000)
      ..mark('delta', Mark.wishlist);
    await tester.pumpAndSettle();
    final back = store.value.entryOf('delta')!;
    expect(back.photo, isNotNull);

    await press(tester, 'have-delta');
    await press(tester, 'undo-delta');
    expect(store.value.entryOf('delta'), back);
  });

  for (final lang in ['en', 'nb', 'fi', 'sv']) {
    for (final text in [1.0, 2.0]) {
      testWidgets('a second tap changes nothing, $lang at $text', (
        tester,
      ) async {
        final store = await pumpFind(tester, language: lang);
        smallPhone(tester, store, text);
        await tester.pumpAndSettle();
        for (final (button, mug, mark) in [
          ('have', 'delta', Mark.owned),
          ('want', 'beta', Mark.wishlist),
          ('have', 'gamma', Mark.owned), // wished before
        ]) {
          if (mug == 'gamma') store.mark(mug, Mark.wishlist);
          // The search field scrolls away with large text.
          tester
              .state<ScrollableState>(find.byType(Scrollable).first)
              .position
              .jumpTo(0);
          await tester.pumpAndSettle();
          await type(tester, mug);
          await tester.ensureVisible(key('$button-$mug'));
          await tester.pumpAndSettle();
          final was = tester.getRect(key('$button-$mug'));

          await doubleTap(tester, was.center);
          expect(store.value.markOf(mug), mark);
          expect(tester.getRect(key('$button-$mug')), was);
          // Undo stands where the button was, as large as it.
          final undo = key('undo-$mug');
          expect(tester.getRect(undo), was);

          await tester.ensureVisible(undo);
          await tester.pumpAndSettle();
          final held = tester.getRect(key('$button-$mug'));
          final before = mug == 'gamma' ? Mark.wishlist : null;
          await doubleTap(tester, tester.getCenter(undo));
          expect(store.value.markOf(mug), before);
          expect(tester.getRect(key('$button-$mug')), held);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final lang in ['en', 'nb', 'fi', 'sv']) {
    for (final text in [1.0, 2.0]) {
      testWidgets('no row moves when a mug is added, $lang at $text', (
        tester,
      ) async {
        final store = await pumpFind(tester, language: lang);
        tester.view.physicalSize = const Size(360, 2400);
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();
        // Every row that is built, as it lies.
        Map<String, Rect> rows() => {
          for (final mug in ['alpha', 'beta', 'gamma', 'delta'])
            if (key('find-$mug').evaluate().isNotEmpty)
              mug: tester.getRect(key('find-$mug')),
        };
        final was = rows();
        expect(was.length, greaterThan(1));
        final [first, second, ...] = was.keys.toList();
        await tester.ensureVisible(key('have-$first'));
        await tester.pumpAndSettle();
        final before = rows();
        await press(tester, 'have-$first');
        expect(store.value.markOf(first), Mark.owned);
        expect(rows(), before);
        await press(tester, 'undo-$first');
        expect(store.value.markOf(first), isNull);
        expect(rows(), before);
        await press(tester, 'want-$first');
        expect(store.value.markOf(first), Mark.wishlist);
        expect(find.text(Strings.onYourWishlist), findsOneWidget);
        expect(rows(), before);
        // The wished mug can still be had, and Undo follows the last tap.
        await press(tester, 'have-$first');
        expect(store.value.markOf(first), Mark.owned);
        expect(rows(), before);
        await press(tester, 'undo-$first');
        expect(store.value.entryOf(first), isNull);
        expect(rows(), before);
        expect(before.keys, contains(second));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final button in ['have', 'want']) {
    testWidgets('no slip lies over Undo after "$button", largest text', (
      tester,
    ) async {
      final store = await pumpFind(tester);
      smallPhone(tester, store, 2);
      await tester.pumpAndSettle();
      await type(tester, 'delta');
      await tester.ensureVisible(key('$button-delta'));
      await tester.pumpAndSettle();
      await tester.tap(key('$button-delta'));
      await tester.pumpAndSettle();
      expect(find.byType(StickyNoteToast), findsNothing);
      expect(key('undo-delta').hitTestable(), findsOneWidget);
    });
  }

  for (final lang in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('the search key shows the first mug\'s buttons, $lang', (
      tester,
    ) async {
      final store = await pumpFind(tester, language: lang);
      smallPhone(tester, store, 2);
      await tester.pumpAndSettle();
      await tester.showKeyboard(find.byType(EditableText));
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.enterText(find.byType(EditableText), 'delta');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      // The keyboard goes.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      for (final button in ['have-delta', 'want-delta']) {
        expect(key(button).hitTestable(), findsOneWidget, reason: button);
        expect(tester.getRect(key(button)).bottom, lessThanOrEqualTo(640));
      }
    });
  }

  testWidgets('tap, tap down the list adds both mugs', (tester) async {
    final store = await pumpFind(tester);
    final next = tester.getCenter(key('have-beta'));
    await press(tester, 'have-alpha');
    await tester.tapAt(next);
    await tester.pumpAndSettle();
    expect(find.byType(MugDetailScreen), findsNothing);
    expect(store.value.markOf('alpha'), Mark.owned);
    expect(store.value.markOf('beta'), Mark.owned);
  });

  testWidgets('a screen reader hears which mug each button is for', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpFind(tester);
    for (final label in [
      Strings.iHaveItFor('Delta Mug'),
      Strings.iWantItFor('Delta Mug'),
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    await press(tester, 'want-delta');
    expect(find.bySemanticsLabel(Strings.undoFor('Delta Mug')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the screen reader is moved to Undo, then back', (tester) async {
    final handle = tester.ensureSemantics();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final focused = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
      SystemChannels.accessibility,
      (message) async {
        final map = message! as Map;
        if (map['type'] == 'focus') focused.add(map['nodeId']);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler(
        SystemChannels.accessibility,
        null,
      ),
    );
    int node(String label) =>
        tester.getSemantics(find.bySemanticsLabel(label)).id;
    await pumpFind(tester);

    await press(tester, 'want-delta');
    expect(focused, [node(Strings.undoFor('Delta Mug'))]);
    await press(tester, 'undo-delta');
    expect(focused.last, node(Strings.iWantItFor('Delta Mug')));
    handle.dispose();
  });

  testWidgets('keyboard focus stays on the row', (tester) async {
    await pumpFind(tester);
    bool on(String name) => Focus.of(
      tester.element(
        find
            .descendant(of: key(name), matching: find.byType(CustomPaint))
            .first,
      ),
    ).hasPrimaryFocus;
    Future<void> enter(String name) async {
      Focus.of(
        tester.element(
          find
              .descendant(of: key(name), matching: find.byType(CustomPaint))
              .first,
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    await enter('have-delta');
    expect(on('undo-delta'), isTrue);
    await enter('undo-delta');
    expect(on('have-delta'), isTrue);
  });

  testWidgets('a finger tap leaves the keyboard in the search field', (
    tester,
  ) async {
    await pumpFind(tester);
    await type(tester, 'delta');
    await press(tester, 'have-delta');
    expect(tester.testTextInput.isVisible, isTrue);
  });

  group('"Find by name" of the add choice', () {
    for (final (name, door) in [('the ghost mug', find.byType(GhostMug))]) {
      testWidgets('after $name opens Find, and Back returns to the shelf', (
        tester,
      ) async {
        await pumpFind(
          tester,
          route: AppRoutes.shelf,
          entries: {'alpha': entry(Mark.owned)},
        );
        await tester.tap(door.last);
        await tester.pumpAndSettle();
        await press(tester, 'add-list');
        expect(find.byType(FindScreen), findsOneWidget);
        expect(key('have-delta'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(FindScreen), findsNothing);
        expect(key('shelf-find').hitTestable(), findsOneWidget);
      });
    }
  });

  testWidgets('with no camera services Find offers no camera', (tester) async {
    await pumpFind(tester);
    await type(tester, 'zzzzzz');
    expect(key('find-all'), findsOneWidget);
    expect(key('find-camera'), findsNothing);
  });

  testWidgets('a small phone with the largest size keeps the shelf buttons '
      'at the top, with room for a mug', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection(
      entries: {for (var i = 0; i < 30; i++) 'extra-$i': entry(Mark.owned)},
      settings: const AppSettings(uiSize: UiSize.extraLarge),
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: fixtureCatalog(extra: 30)),
        collection: store,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PinnedHeaderSliver), findsOneWidget);
    expect(find.byType(ShelfMug).hitTestable(), findsWidgets);
    final list = find.byType(CustomScrollView).last;
    await tester.drag(list, const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(key('shelf-camera').hitTestable(), findsOneWidget);
    expect(key('shelf-find').hitTestable(), findsOneWidget);
    expect(find.byType(ShelfMug).hitTestable(), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in landscape the shelf buttons scroll away', (tester) async {
    await pumpFind(
      tester,
      route: AppRoutes.shelf,
      extra: 30,
      entries: {for (var i = 0; i < 30; i++) 'extra-$i': entry(Mark.owned)},
    );
    tester.view.physicalSize = const Size(640, 360);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(find.byType(PinnedHeaderSliver), findsNothing);
    await tester.drag(
      find.byType(CustomScrollView).last,
      const Offset(0, -1500),
    );
    await tester.pumpAndSettle();
    expect(key('shelf-find').hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('the shelf buttons', () {
    testWidgets('Find opens the Find page', (tester) async {
      await pumpFind(
        tester,
        route: AppRoutes.shelf,
        entries: {'alpha': entry(Mark.owned)},
      );
      expect(key('shelf-camera'), findsOneWidget);
      await tester.tap(key('shelf-find'));
      await tester.pumpAndSettle();
      expect(find.byType(FindScreen), findsOneWidget);
    });

    testWidgets('stay at the top while the shelf scrolls', (tester) async {
      await pumpFind(
        tester,
        route: AppRoutes.shelf,
        extra: 150,
        entries: {for (var i = 0; i < 150; i++) 'extra-$i': entry(Mark.owned)},
      );
      final list = find.byType(CustomScrollView).last;
      await tester.drag(list, const Offset(0, -3000));
      await tester.pumpAndSettle();
      final at = tester.getRect(key('shelf-find'));
      await tester.drag(list, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.getRect(key('shelf-find')), at);
    });
  });
}
