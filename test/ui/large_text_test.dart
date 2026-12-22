// Pages, dialogs and slips at large text on a small phone: nothing is cut and
// there is always a way on.
import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/owned_since_sheet.dart';
import 'package:mukihylly/ui/screens/settings/backup_rows.dart';
import 'package:mukihylly/ui/widgets/ghost_mug.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// A collection that could not be read, with a set-aside copy of it.
class _UnreadStore extends CollectionStore {
  _UnreadStore()
    : super(
        file: CollectionFile(() async => Directory.systemTemp),
        saveDelay: const Duration(days: 1),
      ) {
    value = const CollectionState(loaded: true);
    addTearDown(dispose);
  }

  @override
  bool get keptBadFile => true;

  @override
  Future<SetAsideCollection?> newestSetAside() async => SetAsideCollection(
    File('unused'),
    CollectionState(
      entries: {'a': CollectionEntry(mark: Mark.owned, added: DateTime(2026))},
      loaded: true,
    ),
    DateTime(2026, 12, 15),
  );

  @override
  Future<List<SetAsideCollection>> undoable() async => const [];
}

/// A 360 dp phone with the phone's own font at [font].
Future<BuildContext> _host(WidgetTester tester, {double font = 1}) async {
  tester.view
    ..physicalSize = const Size(720, 1480)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = font;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: SizedBox.expand()),
    ),
  );
  return tester.element(find.byType(Scaffold));
}

/// The app on a 360 dp phone at Extra large, the phone's own font at [font].
Future<CollectionStore> _app(
  WidgetTester tester, {
  double font = 1,
  Map<String, CollectionEntry> entries = const {},
  Catalog? catalog,
  String? error,
  bool noCatalog = false,
  String? route,
  String language = 'en',
}) async {
  tester.view
    ..physicalSize = const Size(720, 1480)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = font;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final store = fakeCollection(entries: entries);
  store.value = CollectionState(
    entries: entries,
    settings: AppSettings(uiSize: UiSize.extraLarge, language: language),
    loaded: true,
  );
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(
        catalog: noCatalog ? null : catalog ?? sampleCatalog(),
        error: error,
      ),
      collection: store,
    ),
  );
  if (route != null) {
    unawaited(
      tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route),
    );
  }
  await tester.pumpAndSettle();
  return store;
}

RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    );

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('a slip with a button takes the page width', (tester) async {
    const message =
        'Your saved mugs could not be read. The old file is kept aside.';
    const action = 'Save a copy now';
    final context = await _host(tester, font: 2);
    StickyNoteToast.show(
      context,
      message: message,
      actionLabel: action,
      onAction: () {},
    );
    await tester.pumpAndSettle();
    expect(_paragraph(tester, action).didExceedMaxLines, isFalse);
    expect(tester.getSize(find.text(message)).width, greaterThan(280));
    expect(tester.getRect(find.text(message)).top, greaterThanOrEqualTo(0));
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
  });

  for (final reader in [false, true]) {
    testWidgets('an error slip waits 10 s (screen reader: $reader)', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(accessibleNavigation: reader);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final context = await _host(tester);
      final note = StickyNoteToast.show(
        context,
        message: 'That did not work.',
        isError: true,
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 9500));
      await tester.pumpAndSettle();
      expect(note.isGone, isFalse);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(note.isGone, isTrue);
    });
  }

  testWidgets('the calendar days are whole with a big phone font', (
    tester,
  ) async {
    final context = await _host(tester, font: 2);
    unawaited(
      showOwnedSinceSheet(
        context,
        current: OwnedSince.exact(DateTime(2026, 11, 28)),
        added: DateTime(2026, 11, 28),
        today: DateTime(2026, 12, 22),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('owned-pick-day')));
    await tester.pumpAndSettle();
    final day = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.text('28'), matching: find.byType(RichText)),
    );
    expect(day.textScaler.scale(10), lessThanOrEqualTo(13));
  });

  testWidgets('the add choices use the whole note with large text', (
    tester,
  ) async {
    await _app(tester, font: 2);
    await tester.ensureVisible(find.byType(GhostMug));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GhostMug));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.text(Strings.addListLine)).width,
      greaterThan(170),
    );
  });

  testWidgets('a button shows all its words at the largest size', (
    tester,
  ) async {
    await _app(tester, font: 2);
    for (final label in [Strings.addCameraTitle, Strings.addListTitle]) {
      expect(_paragraph(tester, label).maxLines, isNull);
    }
  });

  testWidgets('the chosen day is whole on its button', (tester) async {
    final context = await _host(tester);
    final scaled = MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(1.3));
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => MediaQuery(
          data: scaled,
          child: Center(
            child: SizedBox(
              width: 260,
              child: OwnedSinceSheet(
                current: OwnedSince.exact(DateTime(2026, 11, 28)),
                added: DateTime(2026, 11, 28),
                today: DateTime(2026, 12, 22),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('owned-pick-day'));
    final words = tester.renderObject<RenderParagraph>(
      find.descendant(of: button, matching: find.byType(RichText)),
    );
    expect(words.didExceedMaxLines, isFalse);
  });

  testWidgets('the way back to unread mugs comes first', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: _UnreadStore(),
      ),
    );
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.safe),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('restore-aside'))).dy,
      lessThan(tester.getTopLeft(find.text(Strings.importTitle)).dy),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('restore-aside'))).dy,
      lessThan(tester.getTopLeft(find.byType(CopyNowRow)).dy),
    );
  });

  testWidgets('a failed or empty page has a button that helps', (
    tester,
  ) async {
    await _app(tester, route: AppRoutes.mug('nope'));
    expect(find.byKey(const ValueKey('not-found-find')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _app(tester, noCatalog: true, error: Strings.catalogLoadFailed);
    expect(find.byKey(const ValueKey('catalog-retry')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _app(tester, route: AppRoutes.shelfSeries('Valley Days'));
    await tester.tap(find.byKey(const ValueKey('series-show-all')));
    await tester.pumpAndSettle();
    expect(find.text(Strings.shelfSeriesEmpty), findsNothing);
  });

  test('the praise for a full collection is in the app language', () {
    final english = Strings.allOwnedQuotes;
    addTearDown(() => L10n.setLanguage('en'));
    for (final language in ['nb', 'fi', 'sv']) {
      L10n.setLanguage(language);
      final quotes = Strings.allOwnedQuotes;
      for (var i = 0; i < quotes.length; i++) {
        expect(quotes[i], isNot(english[i]), reason: '$language $i');
      }
    }
  });

  testWidgets('an empty wishlist says so and how to fill it', (tester) async {
    await _app(tester, route: AppRoutes.missingWishlist);
    expect(find.text(Strings.wishlistEmpty), findsOneWidget);
    expect(find.text(Strings.showAll), findsOneWidget);
  });

  testWidgets('the heart in Missing is spoken with the mug name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _app(tester, route: AppRoutes.missing);
    expect(
      find.bySemanticsLabel(
        RegExp('^Put .+ on my wishlist\$'),
        skipOffstage: false,
      ),
      findsWidgets,
    );
    expect(find.bySemanticsLabel(Strings.wishAdd), findsNothing);
    handle.dispose();
  });

  testWidgets('the note hint is whole', (tester) async {
    await _app(
      tester,
      font: 2,
      route: AppRoutes.mug(sampleCatalog().mugs.first.id),
      entries: {
        sampleCatalog().mugs.first.id: CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026),
        ),
      },
    );
    await tester.scrollUntilVisible(
      find.text(Strings.noteHint),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(_paragraph(tester, Strings.noteHint).maxLines, isNull);
  });

  test('money is written the way of the app language', () {
    addTearDown(() => L10n.setLanguage('en'));
    expect(Strings.money(12345, DisplayCurrency.eur), '€12,345');
    for (final language in ['nb', 'fi', 'sv']) {
      L10n.setLanguage(language);
      expect(
        Strings.money(12345, DisplayCurrency.eur),
        '12\u00a0345\u00a0€',
      );
    }
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('a typed price is read and stored the same: $language', (
      tester,
    ) async {
      addTearDown(() => L10n.setLanguage('en'));
      final id = sampleCatalog().mugs.first.id;
      final store = await _app(
        tester,
        route: AppRoutes.mug(id),
        language: language,
        entries: {
          id: CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026),
            value: 12.5,
          ),
        },
      );
      final field = find.byKey(const ValueKey('value-input'));
      await tester.scrollUntilVisible(
        field,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.widget<TextField>(field).controller!.text,
        language == 'en' ? '12.5' : '12,5',
      );
      for (final typed in ['30,5', '30.5']) {
        await tester.enterText(field, '');
        await tester.enterText(field, typed);
        expect(store.value.entries[id]!.value, 30.5, reason: typed);
      }
    });
  }

  testWidgets('the series chip keeps 8 dp from Add and Find', (tester) async {
    await _app(
      tester,
      route: AppRoutes.shelfSeries('Valley Days'),
      entries: {
        'vd-1991-lantern': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026),
        ),
      },
    );
    final chip = find.byKey(const ValueKey('series-filter'));
    for (final key in ['shelf-add', 'shelf-find']) {
      final button = find.byKey(ValueKey(key));
      if (button.evaluate().isEmpty) continue;
      expect(
        tester.getRect(chip).top - tester.getRect(button).bottom,
        greaterThanOrEqualTo(8 * 1.3 - 0.5),
      );
    }
  });

  for (final size in [UiSize.normal, UiSize.extraLarge]) {
    testWidgets('the unread notice leaves the first buttons free: $size', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(720, 1480)
        ..devicePixelRatio = 2
        ..padding = const FakeViewPadding(top: 48, bottom: 96)
        ..viewPadding = const FakeViewPadding(top: 48, bottom: 96);
      addTearDown(tester.view.reset);
      addTearDown(() => L10n.setLanguage('en'));
      final store = _UnreadStore();
      store.value = CollectionState(
        settings: AppSettings(uiSize: size, language: 'fi'),
        loaded: true,
      );
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: store,
        ),
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      final note = tester.getRect(find.byType(StickyNoteToast));
      for (final key in ['empty-camera', 'empty-name']) {
        final button = tester.getRect(find.byKey(ValueKey(key)));
        expect(note.bottom, lessThan(button.top + 0.5), reason: key);
      }
      await tester.pump(const Duration(seconds: 20));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('the calendar month is whole at Extra large', (tester) async {
    final id = sampleCatalog().mugs.first.id;
    await _app(
      tester,
      route: AppRoutes.mug(id),
      entries: {
        id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 11, 28)),
      },
    );
    for (final key in ['owned-since-edit', 'owned-pick-day']) {
      final target = find.byKey(ValueKey(key));
      await tester.scrollUntilVisible(
        target,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    expect(_paragraph(tester, 'November 2026').didExceedMaxLines, isFalse);
  });

  testWidgets('a short slip keeps its small size', (tester) async {
    final context = await _host(tester);
    StickyNoteToast.show(context, message: 'On the shelf!');
    await tester.pumpAndSettle();
    expect(tester.getSize(find.text('On the shelf!')).width, lessThan(176));
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
  });
}
