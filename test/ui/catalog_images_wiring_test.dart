import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/pack_image_provider.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/catalog_mug_image.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_pack.dart';
import '../helpers/wait_for.dart';

CollectionEntry owned() =>
    CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1));

void main() {
  late Directory temp;
  late PackProbe probe;

  setUp(() => temp = Directory.systemTemp.createTempSync('images_wiring'));
  tearDown(() {
    probe.dispose();
    temp.deleteSync(recursive: true);
  });

  Future<CollectionStore> pumpAt(
    WidgetTester tester,
    String route, {
    required Catalog catalog,
    Map<String, CollectionEntry> entries = const {},
  }) async {
    final store = fakeCollection(entries: entries);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: catalog),
        collection: store,
        refresh: probe.refresh,
        imagePack: probe.pack,
        images: probe.images,
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
    await tester.pumpAndSettle();
    return store;
  }

  /// Writes a pack with the entries [indexes] and tells the probe it is on the
  /// phone. The probe opens it in the real zone, where file I/O finishes.
  Future<File> install(
    WidgetTester tester,
    List<int> indexes, {
    Set<int> cutouts = const {},
    Map<int, String> credits = const {},
  }) async {
    final file = await tester.runAsync(() async {
      final file = await writePack(
        temp,
        indexes,
        cutouts: cutouts,
        credits: credits,
      );
      probe.install();
      if (probe.refresh.imagesEnabled && probe.refresh.restored) {
        await waitFor(() => probe.images.active, reason: 'the pack to open');
      }
      return file;
    });
    return file!;
  }

  /// The names of the pack entries the screen has asked for, from the
  /// `Image` widgets that are built.
  List<String> shownEntries(WidgetTester tester) => [
    // Plain pictures are an `Image`; greyed ones and cut-outs a box
    // decoration (their colour filter needs it).
    for (final image in tester.widgetList<Image>(find.byType(Image)))
      if (image.image case ResizeImage(imageProvider: PackImageProvider p))
        p.name,
    for (final box in tester.widgetList<DecoratedBox>(
      find.byType(DecoratedBox),
    ))
      if (box.decoration case BoxDecoration(
        image: DecorationImage(
          image: ResizeImage(imageProvider: PackImageProvider p),
        ),
      ))
        p.name,
  ];

  /// Every built [Image] but the scene behind the page (its layers are
  /// pictures too, and are not mug pictures).
  Finder mugImages() => find.byWidgetPredicate((w) {
    if (w is! Image) return false;
    final provider = w.image;
    return !(provider is ResizeImage &&
        provider.imageProvider is AssetImage &&
        (provider.imageProvider as AssetImage).assetName.startsWith(
          'assets/scenes/',
        ));
  });

  Finder placeholders() => find.descendant(
    of: find.byType(MugImage),
    matching: find.byType(PencilIcon),
  );

  /// The cut-paper mugs: what the detail page and a Not yet owned row draw
  /// where there is no picture.
  Finder pencilMugs() => find.byType(PencilMug);

  group('with a pack', () {
    setUp(() => probe = PackProbe(temp));

    testWidgets('the detail screen shows the entry named by the mug', (
      tester,
    ) async {
      await install(tester, [1, 2]);

      await pumpAt(
        tester,
        AppRoutes.mug('m1'),
        catalog: catalogWithImages(4, noImage: {2}),
      );
      await settleImages(tester);

      expect(shownEntries(tester), ['m1.webp']);
      expect(probe.reads, ['m1.webp']);
      expect(placeholders(), findsNothing);
    });

    testWidgets('a cut-out entry is drawn bare on the detail screen', (
      tester,
    ) async {
      await install(tester, [1, 2], cutouts: {1});

      await pumpAt(tester, AppRoutes.mug('m1'), catalog: catalogWithImages(4));
      await settleImages(tester);

      expect(tester.widget<MugImage>(find.byType(MugImage)).cutout, isTrue);
      expect(find.byType(PencilMugPrint), findsNothing);
      final shown = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(MugImage),
          matching: find.byType(DecoratedBox),
        ),
      );
      final image = (shown.decoration as BoxDecoration).image!.image;
      expect(
        ((image as ResizeImage).imageProvider as PackImageProvider).name,
        'm1.webp',
      );
    });

    /// The colour filter the cut-out of the only [MugImage] on screen is drawn
    /// with: null is full colour.
    ColorFilter? filterShown(WidgetTester tester) {
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(MugImage),
          matching: find.byType(DecoratedBox),
        ),
      );
      return (box.decoration as BoxDecoration).image!.colorFilter;
    }

    testWidgets('the mug page shows the cut-out in colour, owned or not', (
      tester,
    ) async {
      await install(tester, [1], cutouts: {1});
      final store = await pumpAt(
        tester,
        AppRoutes.mug('m1'),
        catalog: catalogWithImages(2),
      );
      await settleImages(tester);

      for (final mark in [null, Mark.owned, Mark.wishlist]) {
        if (mark != null) {
          store.toggle('m1', mark);
          await tester.pumpAndSettle();
          await settleImages(tester);
        }
        final mug = tester.widget<MugImage>(find.byType(MugImage));
        expect(mug.greyed, isFalse, reason: '$mark');
        expect(filterShown(tester), isNull, reason: '$mark');
      }
    });

    for (final (inPack, line) in [
      (null, null),
      ('Test Person', 'Photo: Test Person. Background removed.'),
    ]) {
      testWidgets(
        'a new catalog name over ${inPack == null ? 'an old pack '
                  'shows no line' : 'the pack that carries it shows'}',
        (tester) async {
          await install(tester, [1], cutouts: {1}, credits: {1: ?inPack});
          await pumpAt(
            tester,
            AppRoutes.mug('m1'),
            catalog: Catalog.fromJson({
              'version': 2,
              'mugs': [
                {
                  'id': 'm1',
                  'name': 'Mug',
                  'image': 'm1.webp',
                  'photo_credit': 'Test Person',
                },
              ],
            }),
          );
          await settleImages(tester);

          expect(shownEntries(tester), ['m1.webp']);
          expect(
            find.byKey(const ValueKey('photo-credit')),
            line == null ? findsNothing : findsOneWidget,
          );
          if (line != null) expect(find.text(line), findsOneWidget);
        },
      );
    }

    testWidgets('the shelf and Not yet owned both show colour', (tester) async {
      await install(tester, [0, 1], cutouts: {0, 1});
      await pumpAt(
        tester,
        AppRoutes.shelf,
        catalog: catalogWithImages(2),
        entries: {'m1': owned()},
      );
      await settleImages(tester);
      expect(tester.widget<MugImage>(find.byType(MugImage)).greyed, isFalse);

      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(AppRoutes.missing);
      await tester.pumpAndSettle();
      await settleImages(tester);
      expect(tester.widget<MugImage>(find.byType(MugImage)).greyed, isFalse);
    });

    testWidgets('a plain (not cut-out) entry keeps its card, in colour on '
        'the mug page', (tester) async {
      await install(tester, [1]);
      await pumpAt(tester, AppRoutes.mug('m1'), catalog: catalogWithImages(2));
      await settleImages(tester);

      final mug = tester.widget<MugImage>(find.byType(MugImage));
      expect(mug.cutout, isFalse);
      expect(find.byType(PencilMugPrint), findsOneWidget);
      expect(mug.greyed, isFalse);
      expect(
        find
            .descendant(
              of: find.byType(MugImage),
              matching: find.byType(DecoratedBox),
            )
            .evaluate()
            .where(
              (e) =>
                  ((e.widget as DecoratedBox).decoration as BoxDecoration)
                      .image !=
                  null,
            ),
        isEmpty,
        reason: 'a plain Image, no filter',
      );
    });

    testWidgets('a mug with no image shows the placeholder', (tester) async {
      await install(tester, [1]);

      await pumpAt(
        tester,
        AppRoutes.mug('m2'),
        catalog: catalogWithImages(4, noImage: {2}),
      );

      expect(shownEntries(tester), isEmpty);
      expect(pencilMugs(), findsOneWidget);
      expect(probe.reads, isEmpty);
    });

    testWidgets('a name that is not in the pack shows the placeholder', (
      tester,
    ) async {
      await install(tester, [1]);

      await pumpAt(tester, AppRoutes.mug('m3'), catalog: catalogWithImages(4));

      expect(shownEntries(tester), isEmpty);
      expect(pencilMugs(), findsOneWidget);
      expect(probe.reads, isEmpty);
    });

    testWidgets('a shelf tile shows its entry', (tester) async {
      await install(tester, [0, 1, 2]);

      await pumpAt(
        tester,
        AppRoutes.shelf,
        catalog: catalogWithImages(3),
        entries: {'m1': owned()},
      );
      await settleImages(tester);

      expect(shownEntries(tester), ['m1.webp']);
    });

    testWidgets('a list row shows its entry', (tester) async {
      await install(tester, [0, 1, 2]);

      await pumpAt(tester, AppRoutes.missing, catalog: catalogWithImages(3));
      await settleImages(tester);

      expect(
        shownEntries(tester),
        unorderedEquals(['m0.webp', 'm1.webp', 'm2.webp']),
      );
    });

    testWidgets('a failed entry read shows the placeholder, not an error', (
      tester,
    ) async {
      final file = await install(tester, [0, 1]);
      await tester.runAsync(() async {
        final bytes = file.readAsBytesSync();
        file.writeAsBytesSync(bytes.sublist(0, bytes.length - 20));
      });

      await pumpAt(tester, AppRoutes.missing, catalog: catalogWithImages(2));
      await settleImages(tester);

      expect(tester.takeException(), isNull);
      expect(placeholders(), findsWidgets);
    });

    testWidgets('a long catalog reads only the entries of the built rows', (
      tester,
    ) async {
      await install(tester, List.generate(500, (i) => i));

      await pumpAt(tester, AppRoutes.missing, catalog: catalogWithImages(500));
      await settleImages(tester);

      final built = shownEntries(tester);
      expect(built, isNotEmpty);
      // The rows on screen and the few the list builds just beyond them.
      expect(probe.reads.length, lessThan(30));
      expect(probe.reads.toSet().length, probe.reads.length);
      expect(probe.reads.toSet().containsAll(built), isTrue);
      expect(probe.reads, isNot(contains('m499.webp')));
    });
  });

  group('the kill switch', () {
    setUp(() => probe = PackProbe(temp, enabled: false));

    testWidgets('shows only placeholders and reads nothing', (tester) async {
      await install(tester, [0, 1, 2]);

      await pumpAt(tester, AppRoutes.missing, catalog: catalogWithImages(3));
      await settleImages(tester);

      expect(shownEntries(tester), isEmpty);
      expect(mugImages(), findsNothing);
      expect(pencilMugs(), findsNWidgets(3));
      expect(probe.opens, 0);
      expect(probe.reads, isEmpty);
    });

    testWidgets('turned off, the pictures come back with no download', (
      tester,
    ) async {
      await install(tester, [0, 1, 2]);
      await pumpAt(tester, AppRoutes.missing, catalog: catalogWithImages(3));
      expect(shownEntries(tester), isEmpty);

      probe.refresh.setEnabled(true);
      await pumpUntil(
        tester,
        () => probe.images.active,
        reason: 'the pack to open',
      );
      await settleImages(tester);

      expect(shownEntries(tester), hasLength(3));
      expect(probe.pack.value.downloading, isFalse);

      probe.refresh.setEnabled(false);
      await tester.pump();
      expect(shownEntries(tester), isEmpty);
      expect(pencilMugs(), findsNWidgets(3));
    });
  });

  group('without a usable pack', () {
    setUp(() => probe = PackProbe(temp));

    testWidgets('no pack: placeholders, and nothing is opened', (tester) async {
      await pumpAt(tester, AppRoutes.missing, catalog: catalogWithImages(3));
      await settleImages(tester);

      expect(mugImages(), findsNothing);
      expect(pencilMugs(), findsNWidgets(3));
      expect(probe.opens, 0);
    });

    testWidgets('a corrupt pack: placeholders and no error', (tester) async {
      File('${temp.path}/image_pack/pack.mkh')
        ..createSync(recursive: true)
        ..writeAsStringSync('this is not a pack');
      await tester.runAsync(() async {
        final tried = nextNotification(probe.images);
        probe.install();
        await tried;
      });

      await pumpAt(tester, AppRoutes.missing, catalog: catalogWithImages(3));
      await settleImages(tester);

      expect(tester.takeException(), isNull);
      expect(mugImages(), findsNothing);
      expect(pencilMugs(), findsNWidgets(3));
    });

    testWidgets('a screen with no pictures scope shows the placeholder', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: CatalogMugImage(
              mug: catalogWithImages(1).mugs.single,
              size: 48,
            ),
          ),
        ),
      );

      expect(mugImages(), findsNothing);
      expect(placeholders(), findsOneWidget);
    });
  });
}
