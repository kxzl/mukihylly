import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/overview/series_plank.dart';
import 'package:mukihylly/ui/screens/shelf/home_gags.dart';
import 'package:mukihylly/ui/widgets/pet_critter.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// Writes pictures of the pets and the bird flyby on a 360 x 740 dp phone, for
/// a person to look at. Only runs when `PETS_SHOTS` names a folder:
///
///     PETS_SHOTS=/some/folder flutter test test/ui/pets_shots_test.dart
void main() {
  final out = Platform.environment['PETS_SHOTS'];
  final skip = out == null ? 'set PETS_SHOTS to a folder to write shots' : null;
  setUpAll(loadBundledFonts);
  setUp(() {
    BookGag.enabled = true;
    BookGag.now = () => DateTime(2026, 6, 1, 12);
  });
  tearDown(() {
    BookGag.enabled = null;
    BookGag.now = DateTime.now;
    BookGag.turns = 0;
  });

  Future<GlobalKey> start(
    WidgetTester tester,
    String route, {
    required Set<String> owned,
    Finder? until,
    int turn = 0,
  }) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection(
      entries: {
        for (final id in owned)
          id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
      },
    );
    final key = GlobalKey();
    for (final t in [turn, turn - 1]) {
      BookGag.turns = t;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MukihyllyApp(
            repository: fakeRepository(catalog: sampleCatalog()),
            collection: store,
          ),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(route);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();
      if (until == null || until.evaluate().isNotEmpty) break;
    }
    return key;
  }

  Future<void> shot(WidgetTester tester, GlobalKey key, String name) =>
      tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });

  int turnFor(String page, List<BookGagSpot> spots, BookGagSpot spot) => [
    for (var t = 1; t <= 400; t++)
      if (BookGag.pick(page, t, spots) == spot) t,
  ].first;

  const shelfSpots = [
    HomeGags.shelfBird,
    HomeGags.shelfCat,
    HomeGags.shelfDog,
    HomeGags.shelfHedgehog,
  ];

  const four = {
    'vd-1998-kettle',
    'sb-2005-lighthouse',
    'vd-1991-lantern',
    'sb-2009-sailboat',
  };

  testWidgets('empty shelf with the cat and the dog', skip: skip != null, (
    tester,
  ) async {
    final key = await start(tester, AppRoutes.shelf, owned: {});
    await shot(tester, key, 'pr2-empty-shelf');
    // The dog is tapped: its ear twitches, then the tail lifts.
    await tester.tap(find.byType(PetCritter).last);
    await tester.pump();
    for (final (i, ms) in [(1, 60), (2, 220), (3, 240)]) {
      await tester.pump(Duration(milliseconds: ms));
      await shot(tester, key, 'pr2-tap-dog-$i');
    }
    await tester.pumpAndSettle();
  });

  testWidgets('the Overview dog', skip: skip != null, (tester) async {
    final spots = [SeriesRow.seriesStepSpot, SeriesRow.seriesDogSpot];
    final key = await start(
      tester,
      AppRoutes.overview,
      owned: four,
      until: find.byType(PetCritter),
      turn: turnFor('overview', spots, SeriesRow.seriesDogSpot),
    );
    await tester.ensureVisible(find.byType(PetCritter));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    await shot(tester, key, 'pr2-overview-dog');
  });

  testWidgets('the bird flyby, frame by frame', skip: skip != null, (
    tester,
  ) async {
    final key = await start(
      tester,
      AppRoutes.shelf,
      owned: four,
      until: find.byType(PetCritter),
      turn: turnFor('shelf', shelfSpots, HomeGags.shelfBird),
    );
    await shot(tester, key, 'pr2-flyby-0-perched');
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byType(PetCritter));
      await tester.pump(const Duration(milliseconds: 20));
    }
    var now = 100;
    for (final (name, at) in [
      ('1-crouch', 100),
      ('2-takeoff', 400),
      ('3-over', 650),
      ('4-glide', 850),
      ('5-landed', 1300),
      ('6-sitting', 1800),
      ('7-hop-back', 4350),
    ]) {
      await tester.pump(Duration(milliseconds: at - now));
      now = at;
      await shot(tester, key, 'pr2-flyby-$name');
    }
    await tester.pump(const Duration(seconds: 2));
    await shot(tester, key, 'pr2-flyby-8-home');
    expect(find.byType(PencilCritter), findsOneWidget);
  });

  testWidgets(
    'the hedgehog on the shelf, still and curled',
    skip: skip != null,
    (tester) async {
      final key = await start(
        tester,
        AppRoutes.shelf,
        owned: four,
        until: find.byType(PetCritter),
        turn: turnFor('shelf', shelfSpots, HomeGags.shelfHedgehog),
      );
      // The step is the last on the page: scroll it clear of the tabs.
      await tester.ensureVisible(find.byType(PetCritter));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -140));
      await tester.pumpAndSettle();
      await shot(tester, key, 'pets-hedgehog-1-still');
      await tester.tap(find.byType(PetCritter));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 180));
      await shot(tester, key, 'pets-hedgehog-2-curled');
      await tester.pump(const Duration(milliseconds: 300));
      await shot(tester, key, 'pets-hedgehog-3-sniff');
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'the fox on Not yet owned, peeking and ducked',
    skip: skip != null,
    (tester) async {
      const spots = [HomeGags.missingHeart, HomeGags.missingFox];
      final key = await start(
        tester,
        AppRoutes.missing,
        owned: {},
        until: find.byType(PetCritter),
        turn: turnFor('missing', spots, HomeGags.missingFox),
      );
      await shot(tester, key, 'pets-fox-1-peeking');
      await tester.tap(find.byType(PetCritter));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 180));
      await shot(tester, key, 'pets-fox-2-smile');
      await tester.pump(const Duration(milliseconds: 250));
      await shot(tester, key, 'pets-fox-3-ducking');
      await tester.pumpAndSettle();
      await shot(tester, key, 'pets-fox-4-ducked');
    },
  );
}
