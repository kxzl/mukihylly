// The page of one series: every mug in its own place, owned or missing.
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/screens/series/series_mug.dart';
import 'package:mukihylly/ui/screens/series_screen.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_view.dart';
import 'package:mukihylly/ui/widgets/missing_mug.dart';
import 'package:mukihylly/ui/widgets/unread_card.dart';
import 'package:mukihylly/ui/widgets/whole_name.dart';
import 'package:mukihylly/ui/widgets/yes_tick.dart';

import '../../helpers/a11y.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pack.dart';
import '../../helpers/fake_pipeline.dart' hide tinyPng;
import '../../helpers/series_catalog.dart';
import '../../helpers/stand_in_mug.dart';

/// The saved mugs could not be read.
class _LockedStore extends CollectionStore {
  _LockedStore() : super(file: CollectionFile(() async => throw 'locked'));

  @override
  bool get readOnly => true;
}

CollectionEntry _entry(Mark mark, {int duplicates = 0, String? photo}) =>
    CollectionEntry(
      mark: mark,
      added: DateTime(2026, 12, 1),
      duplicates: duplicates,
      photo: photo,
    );

Future<CollectionStore> _open(
  WidgetTester tester, {
  int count = 12,
  Set<int> owned = const {},
  Map<String, CollectionEntry> entries = const {},
  AppSettings settings = const AppSettings(),
  Size size = const Size(360, 740),
  double text = 1,
  String? route,
  CollectionStore? store,
  Catalog? catalog,
  CatalogImages? images,
  CaptureServices? capture,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(() => L10n.setLanguage('en'));
  final collection =
      store ??
      fakeCollection(
        settings: settings,
        entries: {for (final i in owned) 'h$i': _entry(Mark.owned), ...entries},
      );
  await tester.pumpWidget(
    MukihyllyApp(
      key: UniqueKey(),
      repository: fakeRepository(catalog: catalog ?? seriesCatalog(count)),
      collection: collection,
      images: images,
      capture: capture,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(route ?? AppRoutes.series(harbour));
  await tester.pumpAndSettle();
  return collection;
}

Finder _mug(int i) => find.byKey(ValueKey('h$i'));
Finder _key(String key) => find.byKey(ValueKey(key));
Finder _in(int i, Type type) =>
    find.descendant(of: _mug(i), matching: find.byType(type));

/// The mugs built, in the order of the shelf.
List<String> _order(WidgetTester tester) => [
  for (final piece in tester.widgetList<SeriesMugPiece>(
    find.byType(SeriesMugPiece),
  ))
    piece.mug.id,
];

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The heart of a wished mug on the shelf.
Finder _heart(int i) => find.descendant(
  of: _mug(i),
  matching: find.byWidgetPredicate(
    (w) => w is PencilIcon && w.glyph == PencilGlyph.wishlistFilled,
  ),
);

/// Lets the slip run out, so no timer is left.
Future<void> _slipGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 30));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('every mug by year, with its name, year and sign', (
    tester,
  ) async {
    await _open(
      tester,
      owned: {0, 2},
      entries: {'h1': _entry(Mark.wishlist)},
      size: const Size(360, 2400),
    );
    expect(_order(tester), [for (var i = 0; i < 12; i++) 'h$i']);
    expect(find.text('You have 2 of 12'), findsOneWidget);
    for (var i = 0; i < 12; i++) {
      final have = i == 0 || i == 2;
      expect(_in(i, YesTick), have ? findsOneWidget : findsNothing);
      expect(_in(i, MissingMug), have ? findsNothing : findsOneWidget);
      expect(find.text('${1990 + i}'), findsOneWidget);
      expect(_heart(i), i == 1 ? findsOneWidget : findsNothing);
    }
    expect(find.byType(WholeName), findsNWidgets(12));
    // The other series is not here.
    expect(_key('other'), findsNothing);
  });

  testWidgets('a tap on a mug the user has opens its page, and Back returns '
      'to the same place', (tester) async {
    await _open(tester, count: 40, owned: {20});
    await tester.scrollUntilVisible(
      _mug(20),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(_mug(20));
    await tester.pumpAndSettle();
    final at = tester.getRect(_mug(20));
    await tester.tap(_mug(20));
    await tester.pumpAndSettle();
    expect(find.byType(MugDetailScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MugDetailScreen), findsNothing);
    expect(tester.getRect(_mug(20)), at);
  });

  testWidgets('"I have it" on the card marks the mug in its place, and Undo '
      'takes it back', (tester) async {
    final store = await _open(tester, owned: {0});
    final at = tester.getRect(_mug(4));
    final order = _order(tester);
    await tester.tap(_mug(4));
    await tester.pumpAndSettle();
    expect(store.value.isOwned('h4'), isFalse, reason: 'only a card so far');
    expect(find.text(Strings.youDoNotHaveIt), findsOneWidget);

    await _tap(tester, find.text(Strings.iHaveIt));
    expect(store.value.isOwned('h4'), isTrue);
    expect(find.text('You have 2 of 12'), findsOneWidget);
    expect(_in(4, YesTick), findsOneWidget);
    expect(tester.getRect(_mug(4)), at);
    expect(_order(tester), order);

    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.entryOf('h4'), isNull);
    expect(find.text('You have 1 of 12'), findsOneWidget);
    expect(_in(4, MissingMug), findsOneWidget);
    expect(tester.getRect(_mug(4)), at);
    await _slipGone(tester);
  });

  testWidgets('Undo of "I have it" on a wishlist mug puts the wish back', (
    tester,
  ) async {
    final wish = _entry(Mark.wishlist);
    final store = await _open(tester, entries: {'h1': wish});
    await _tap(tester, _mug(1));
    expect(find.text(Strings.onYourWishlist), findsOneWidget);
    expect(_key('card-want'), findsNothing);
    await _tap(tester, _key('card-have'));
    expect(store.value.isOwned('h1'), isTrue);
    await tester.tap(find.text(Strings.undo));
    await tester.pumpAndSettle();
    expect(store.value.isWishlisted('h1'), isTrue);
    await _slipGone(tester);
  });

  testWidgets('the card: want it, take it off, more, and close', (
    tester,
  ) async {
    final store = await _open(tester);
    await _tap(tester, _mug(1));
    await _tap(tester, _key('card-close'));
    expect(store.value.entries, isEmpty);

    await _tap(tester, _mug(1));
    await _tap(tester, _key('card-want'));
    expect(store.value.isWishlisted('h1'), isTrue);
    expect(_heart(1), findsOneWidget);
    await _tap(tester, find.text(Strings.undo));
    expect(store.value.entries, isEmpty);
    expect(_heart(1), findsNothing);

    await _tap(tester, _mug(1));
    await _tap(tester, _key('card-want'));
    await _slipGone(tester);

    await _tap(tester, _mug(1));
    await _tap(tester, _key('card-unwant'));
    expect(store.value.entries, isEmpty);
    await _slipGone(tester);

    await _tap(tester, _mug(1));
    await _tap(tester, _key('card-more'));
    expect(find.byType(MugDetailScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SeriesScreen), findsOneWidget);
    expect(find.byType(MugDetailScreen), findsNothing);
  });

  testWidgets('a mark builds only its own step again', (tester) async {
    final store = await _open(tester, size: const Size(360, 2400));
    Widget row(int i) => tester.widget(
      find.ancestor(of: _mug(i), matching: find.byType(StepRow)),
    );
    final first = row(0), second = row(3);
    store.mark('h4', Mark.owned);
    await tester.pumpAndSettle();
    expect(row(0), same(first));
    expect(row(3), isNot(same(second)));
  });

  group('show only the missing', () {
    testWidgets('not for 12 mugs, but for 13', (tester) async {
      await _open(tester);
      expect(_key('series-filter'), findsNothing);
      await _open(tester, count: 13);
      expect(find.text(Strings.showOnlyMissing), findsOneWidget);
    });

    testWidgets('hides the mugs the user has, says so, and goes back', (
      tester,
    ) async {
      await _open(
        tester,
        count: 14,
        owned: {0, 2, 5},
        size: const Size(360, 2400),
      );
      final handle = tester.ensureSemantics();
      await _tap(tester, _key('series-filter'));
      expect(find.text(Strings.onlyMissingShown), findsOneWidget);
      // A screen reader is told as it appears.
      expect(
        tester
            .getSemantics(find.text(Strings.onlyMissingShown))
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(_order(tester), [
        for (var i = 0; i < 14; i++)
          if (!{0, 2, 5}.contains(i)) 'h$i',
      ]);
      // The count is still about the whole series.
      expect(find.text('You have 3 of 14'), findsOneWidget);

      await _tap(tester, find.text(Strings.seeWholeSeries));
      expect(_order(tester), hasLength(14));
      expect(find.text(Strings.onlyMissingShown), findsNothing);
      handle.dispose();
    });

    testWidgets('a mug marked there stays in its place', (tester) async {
      await _open(tester, count: 14, owned: {0}, size: const Size(360, 2400));
      await _tap(tester, _key('series-filter'));
      final order = _order(tester);
      final at = tester.getRect(_mug(3));
      await _tap(tester, _mug(3));
      await _tap(tester, _key('card-have'));
      expect(_order(tester), order);
      expect(tester.getRect(_mug(3)), at);
      expect(_in(3, YesTick), findsOneWidget);
      await _slipGone(tester);
    });

    testWidgets('the last missing mug marked leaves a way back', (
      tester,
    ) async {
      await _open(tester, count: 13, owned: {for (var i = 1; i < 13; i++) i});
      await _tap(tester, _key('series-filter'));
      await _tap(tester, _mug(0));
      await _tap(tester, _key('card-have'));
      expect(find.text('You have all 13'), findsOneWidget);
      expect(_order(tester), ['h0']);
      await _slipGone(tester);
      await _tap(tester, _key('series-filter'));
      expect(_order(tester).length, greaterThan(1));
    });
  });

  testWidgets('all owned: says so, with no signs to explain', (tester) async {
    await _open(tester, owned: {for (var i = 0; i < 12; i++) i});
    expect(find.text('You have all 12'), findsOneWidget);
    expect(find.byType(SeriesSigns), findsNothing);
    expect(find.byType(MissingMug), findsNothing);
  });

  testWidgets('a series of one', (tester) async {
    await _open(tester, count: 1);
    expect(find.text('You have 0 of 1'), findsOneWidget);
    expect(_order(tester), ['h0']);
    await _tap(tester, _mug(0));
    await _tap(tester, _key('card-have'));
    // The line on top; the signs say it too.
    expect(find.text(Strings.youHaveIt), findsWidgets);
    expect(tester.takeException(), isNull);
    await _slipGone(tester);
  });

  testWidgets('a series of 40 builds only what is near the screen', (
    tester,
  ) async {
    await _open(tester, count: 40);
    expect(_order(tester).length, lessThan(30));
    await tester.scrollUntilVisible(
      _mug(39),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    expect(_mug(39), findsOneWidget);
  });

  testWidgets('a mug with an own photo stands with that photo', (tester) async {
    final docs = Directory.systemTemp.createTempSync('series-photo');
    addTearDown(() => docs.deleteSync(recursive: true));
    File('${docs.path}/photos/h0.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(tinyPng);
    await _open(
      tester,
      entries: {'h0': _entry(Mark.owned, photo: 'photos/h0.png')},
      capture: CaptureServices(
        photos: PhotoStore(docs),
        pipeline: FakePipeline(),
        camera: FakeCameraGateway.new,
      ),
    );
    final image = tester.widget<Image>(_in(0, Image)).image as ResizeImage;
    expect(image.imageProvider, isA<FileImage>());
    expect(
      (image.imageProvider as FileImage).file.path,
      endsWith('photos/h0.png'),
    );
    expect(_in(0, YesTick), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing mug with a picture: pale, in its place, in a dashed '
      'line that follows the mug', (tester) async {
    final docs = Directory.systemTemp.createTempSync('series-pack');
    addTearDown(() => docs.deleteSync(recursive: true));
    final refresh = FakeRefresh();
    final picture = (await tester.runAsync(() => standInMug(0)))!;
    await _open(
      tester,
      images: ShotPictures(
        pack: ImagePackRepository(
          documents: () async => docs,
          refresh: refresh,
        ),
        refresh: refresh,
        pics: {'h0': picture},
      ),
    );
    List<DashedRingsPainter> lines() => tester
        .widgetList<CustomPaint>(_in(0, CustomPaint))
        .map((paint) => paint.foregroundPainter)
        .whereType<DashedRingsPainter>()
        .toList();
    // The decode and the outline are real work, outside the test's clock: wait
    // for the outline itself, however slow the machine is (20 s at most).
    for (var i = 0; i < 200; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      if (lines().any((line) => line.rings.isNotEmpty)) break;
    }

    final image = tester.widget<Image>(_in(0, Image));
    expect(image.opacity!.value, inInclusiveRange(0.2, 0.6));
    final drawn = find.descendant(of: _mug(0), matching: find.byType(RawImage));
    expect(tester.widget<RawImage>(drawn).image, isNotNull);
    // As big as on a mug the user has, so nothing moves when it is marked.
    final side =
        tester.getSize(_in(0, MissingMug)).width - PencilPopUp.mugSlotRoom;
    expect(tester.getSize(drawn), Size.square(side));

    final line = lines().single;
    // Round the china (mask_rings), not the card of a plain photo.
    expect(line.rings, isNotEmpty);
    final xs = [for (final ring in line.rings) ...ring.map((p) => p.dx)];
    final box = tester
        .getRect(drawn)
        .shift(-tester.getTopLeft(_in(0, MissingMug)));
    expect(xs.reduce((a, b) => a < b ? a : b), greaterThan(box.left));
    expect(xs.reduce((a, b) => a > b ? a : b), lessThan(box.right));
  });

  testWidgets('the card says when a retired mug was retired', (tester) async {
    await _open(
      tester,
      catalog: Catalog.fromJson({
        'version': 1,
        'mugs': [
          {'id': 'h0', 'name': 'Old', 'retired': 2001, 'series': harbour},
          {'id': 'h1', 'name': 'New', 'series': harbour},
        ],
      }),
    );
    await _tap(tester, _mug(0));
    expect(find.text(Strings.retiredIn(2001)), findsOneWidget);
    await _tap(tester, _key('card-close'));
    await _tap(tester, _mug(1));
    expect(find.textContaining('Retired'), findsNothing);
  });

  testWidgets('a missing mug with no picture is a dashed mug', (tester) async {
    await _open(tester);
    final line = tester
        .widgetList<CustomPaint>(_in(0, CustomPaint))
        .map((paint) => paint.foregroundPainter)
        .whereType<DashedRingsPainter>()
        .single;
    // The mug and the hole in its handle.
    expect(line.rings, hasLength(2));
  });

  testWidgets('saved mugs that could not be read: nothing is called missing', (
    tester,
  ) async {
    final store = _LockedStore()..value = const CollectionState(loaded: true);
    addTearDown(store.dispose);
    final handle = tester.ensureSemantics();
    await _open(tester, count: 14, store: store);
    expect(find.byType(UnreadCard), findsOneWidget);
    expect(find.text(Strings.mugCount(14)), findsOneWidget);
    expect(find.textContaining('You have'), findsNothing);
    expect(find.text(Strings.isMissing), findsNothing);
    expect(_key('series-filter'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(', ${Strings.isMissing}')),
      findsNothing,
    );

    await _tap(tester, _mug(0));
    expect(find.text(Strings.youDoNotHaveIt), findsNothing);
    await _tap(tester, _key('card-have'));
    expect(store.value.entries, isEmpty);
    expect(find.text(Strings.collectionReadOnly), findsWidgets);
    await _slipGone(tester);
    handle.dispose();
  });

  testWidgets('a screen reader hears name, year, and have it or missing', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _open(
      tester,
      entries: {
        'h0': _entry(Mark.owned),
        'h1': _entry(Mark.owned, duplicates: 1),
        'h2': _entry(Mark.wishlist),
      },
    );
    for (final label in [
      'Morning Ferry, 1990, ${Strings.youHaveIt}',
      'Rope and Anchor, 1991, ${Strings.youHaveCount(2)}',
      'Gull on a Post, 1992, Missing, ${Strings.onYourWishlist}',
      'Lighthouse Keeper, 1993, Missing',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    // Two of one mug: the number is on the shelf too.
    final badges = find.byType(PencilBadge);
    expect(find.descendant(of: _mug(1), matching: badges), findsOneWidget);
    expect(tester.widget<PencilBadge>(badges).label, Strings.copiesBadge(2));
    // Once each: the printed name adds nothing.
    expect(find.bySemanticsLabel('Morning Ferry'), findsNothing);
    handle.dispose();
  });

  group('ways in', () {
    testWidgets('the mug page: See the whole series, and Back', (tester) async {
      await _open(tester, route: AppRoutes.mug('h3'));
      await _tap(tester, _key('whole-series'));
      expect(find.byType(SeriesScreen), findsOneWidget);
      expect(_mug(3), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SeriesScreen), findsNothing);
      expect(_key('whole-series'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a second page of the same mug: the first one shows what was '
        'written on the second', (tester) async {
      final store = await _open(
        tester,
        route: AppRoutes.mug('h3'),
        entries: {
          'h3': CollectionEntry(
            mark: Mark.owned,
            added: DateTime(2026, 12, 1),
            note: 'abc',
            value: 10,
          ),
        },
      );
      await _tap(tester, _key('whole-series'));
      await _tap(tester, _mug(3));
      await tester.enterText(_key('note-input').last, 'abc, box is torn');
      await tester.enterText(_key('value-input').last, '40');
      await tester.pumpAndSettle(const Duration(seconds: 2));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      String shown(String key) => tester
          .widget<EditableText>(
            find.descendant(
              of: _key(key),
              matching: find.byType(EditableText),
              matchRoot: true,
            ),
          )
          .controller
          .text;
      expect(shown('note-input'), 'abc, box is torn');
      expect(shown('value-input'), '40');
      await tester.enterText(_key('note-input'), '${shown('note-input')}!');
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(store.value.entryOf('h3')!.note, 'abc, box is torn!');
      expect(store.value.entryOf('h3')!.value, 40);
    });

    testWidgets('Find: the line of a series the search names, and Back with '
        'the search kept', (tester) async {
      await _open(tester, route: AppRoutes.find);
      final line = _key('find-series-$harbour');
      expect(line, findsNothing);
      await tester.enterText(find.byType(EditableText), 'harb');
      await tester.pumpAndSettle();
      await tester.tap(line);
      await tester.pumpAndSettle();
      expect(find.byType(SeriesScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(FindScreen), findsOneWidget);
      expect(find.text('harb'), findsOneWidget);
      expect(line, findsOneWidget);
    });
  });

  group('fits', () {
    for (final width in [320.0, 360.0, 411.0]) {
      for (final size in UiSize.values) {
        testWidgets('$width, ${size.name}', (tester) async {
          for (final language in ['en', 'nb', 'fi', 'sv']) {
            for (final text in [1.0, 1.3, 2.0]) {
              final what = '$language x$text';
              await _open(
                tester,
                count: 13,
                owned: {0, 3},
                entries: {'h1': _entry(Mark.owned, duplicates: 1)},
                settings: AppSettings(
                  language: language,
                  uiSize: size,
                  theme: text == 1.3 ? ThemeSetting.dark : ThemeSetting.light,
                ),
                size: Size(width, 740),
                text: text,
              );
              expect(tester.takeException(), isNull, reason: what);
              // Every name: no word broken without a hyphen.
              final seen = <String>{};
              final list = find.byType(Scrollable).last;
              for (var page = 0; page < 14; page++) {
                for (final name in find.byType(WholeName).evaluate()) {
                  final words = (name.widget as WholeName).name;
                  if (!seen.add(words)) continue;
                  final rich = tester.widget<RichText>(
                    find.descendant(
                      of: find.byWidget(name.widget),
                      matching: find.byType(RichText),
                    ),
                  );
                  _expectWhole(rich, name.size!.width, words, what);
                }
                await tester.drag(list, const Offset(0, -500));
                await tester.pumpAndSettle();
              }
              expect(seen, hasLength(12), reason: what);
              expect(tester.takeException(), isNull, reason: what);
            }
          }
        });
      }
    }

    testWidgets('the card at 320, Extra large, text x2, Finnish', (
      tester,
    ) async {
      final store = await _open(
        tester,
        settings: const AppSettings(language: 'fi', uiSize: UiSize.extraLarge),
        size: const Size(320, 640),
        text: 2,
      );
      await _tap(tester, _mug(0));
      expect(tester.takeException(), isNull);
      await _tap(tester, _key('card-have'));
      expect(store.value.isOwned('h0'), isTrue);
      expect(tester.takeException(), isNull);
      await _slipGone(tester);
    });

    testWidgets('the card meets the guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester);
      await _tap(tester, _mug(0));
      await expectAccessible(tester);
      handle.dispose();
    });
  });
}

/// Every line of [rich], laid out [width] wide, ends at a space or a hyphen,
/// and none is cut off.
void _expectWhole(RichText rich, double width, String name, String what) {
  final painter = TextPainter(
    text: rich.text,
    textDirection: TextDirection.ltr,
    textAlign: rich.textAlign,
    textScaler: rich.textScaler,
    maxLines: rich.maxLines,
  )..layout(maxWidth: width);
  final text = rich.text.toPlainText();
  var at = 0;
  while (at < text.length) {
    final line = painter.getLineBoundary(TextPosition(offset: at));
    final end = line.end;
    if (end >= text.length) break;
    expect(
      ' \n-'.contains(text[end]) || ' \n-'.contains(text[end - 1]),
      isTrue,
      reason: '"$name" breaks as "${text.substring(0, end)}|" at $what',
    );
    at = end + (text[end] == '\n' || text[end] == ' ' ? 1 : 0);
  }
  expect(painter.didExceedMaxLines, isFalse, reason: '$name $what');
  painter.dispose();
}
