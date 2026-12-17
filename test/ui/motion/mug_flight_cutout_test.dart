import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
import 'package:mukihylly/ui/widgets/cutout_tone.dart';
import 'package:mukihylly/ui/widgets/mug_image.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pack.dart';
import '../../helpers/wait_for.dart';
import 'motion_test_utils.dart';

/// The colour filter of the one picture [MugImage] draws under [root].
ColorFilter? filterUnder(WidgetTester tester, Finder root) {
  final images = tester
      .widgetList<DecoratedBox>(
        find.descendant(of: root, matching: find.byType(DecoratedBox)),
      )
      .map((b) => (b.decoration as BoxDecoration).image)
      .whereType<DecorationImage>()
      .toList();
  expect(images, hasLength(1));
  return images.single.colorFilter;
}

void main() {
  late Directory temp;
  late PackProbe probe;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('flight_cut');
    probe = PackProbe(temp);
  });
  tearDown(() {
    probe.dispose();
    temp.deleteSync(recursive: true);
  });

  Future<CollectionStore> open(WidgetTester tester, String route) async {
    await tester.runAsync(() async {
      await writePack(temp, [0, 1, 2], cutouts: {0, 1, 2});
      probe.install();
      await waitFor(() => probe.images.active, reason: 'the pack to open');
    });
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection();
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: catalogWithImages(3)),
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

  final grey = cutoutFilter(owned: false, dark: false);

  testWidgets('a grey mug flies grey, lands grey, and turns to colour when '
      'marked owned', (tester) async {
    final store = await open(tester, AppRoutes.missing);
    expect(
      tester.widgetList<MugImage>(find.byType(MugImage)).first.greyed,
      isTrue,
    );
    final id =
        (tester.widgetList<Hero>(find.byType(Hero)).first.tag as MugFlightTag)
            .mugId;

    await tester.tap(find.byType(MugHero).first);
    await tester.pump();
    await tester.pump();
    await tester.pump(ms(20));

    // In the air: the shuttle is the shelf picture, grey, and the flight
    // opens no filter layer for it.
    expect(find.byType(MugFlightShuttle), findsOneWidget);
    final flying = find.descendant(
      of: find.byType(MugFlightShuttle),
      matching: find.byType(MugImage),
    );
    expect(tester.widget<MugImage>(flying).greyed, isTrue);
    expect(tester.widget<MugImage>(flying).cutout, isTrue);
    expect(filterUnder(tester, flying), grey);
    for (var i = 0; i < 12; i++) {
      await tester.pump(ms(20));
      expect(
        tester.layers.whereType<ColorFilterLayer>(),
        isEmpty,
        reason: 'frame $i',
      );
    }

    await tester.pumpAndSettle();
    expect(find.byType(MugDetailScreen), findsOneWidget);
    expect(find.byType(MugFlightShuttle), findsNothing);
    final page = find.descendant(
      of: find.byType(MugDetailScreen),
      matching: find.byType(MugImage),
    );
    expect(tester.widget<MugImage>(page).greyed, isTrue);
    expect(filterUnder(tester, page), grey);

    // Owned: colour in the very next frame, while the hop plays.
    store.mark(id, Mark.owned);
    await tester.pump();
    expect(tester.widget<MugImage>(page).greyed, isFalse);
    expect(filterUnder(tester, page), isNull);
    await tester.pump(ms(60));
    expect(tester.widget<MugImage>(page).greyed, isFalse);
    expect(tester.layers.whereType<ColorFilterLayer>(), isEmpty);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
