import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/motion.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/mug_detail_screen.dart';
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

  testWidgets('a mug not owned flies in colour and stays in colour on its '
      'page and back', (tester) async {
    final store = await open(tester, AppRoutes.missing);
    // Not yet owned shows its mugs in full colour.
    expect(
      tester.widgetList<MugImage>(find.byType(MugImage)).first.greyed,
      isFalse,
    );
    final id =
        (tester.widgetList<Hero>(find.byType(Hero)).first.tag as MugFlightTag)
            .mugId;
    final flying = find.descendant(
      of: find.byType(MugFlightShuttle),
      matching: find.byType(MugImage),
    );
    final page = find.descendant(
      of: find.byType(MugDetailScreen),
      matching: find.byType(MugImage),
    );

    // In the air: the shuttle is the picture that took off, and the flight
    // opens no filter layer for it.
    Future<void> checkFlight() async {
      await tester.pump();
      await tester.pump();
      await tester.pump(ms(20));
      expect(find.byType(MugFlightShuttle), findsOneWidget);
      expect(tester.widget<MugImage>(flying).greyed, isFalse);
      expect(tester.widget<MugImage>(flying).cutout, isTrue);
      expect(filterUnder(tester, flying), isNull);
      for (var i = 0; i < 12; i++) {
        await tester.pump(ms(20));
        expect(
          tester.layers.whereType<ColorFilterLayer>(),
          isEmpty,
          reason: 'frame $i',
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(MugFlightShuttle), findsNothing);
    }

    await tester.tap(find.byType(MugHero).first);
    await checkFlight();
    expect(find.byType(MugDetailScreen), findsOneWidget);
    expect(find.text(Strings.notHaveMug), findsOneWidget);
    expect(tester.widget<MugImage>(page).greyed, isFalse);
    expect(filterUnder(tester, page), isNull);

    // Back: still in colour.
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await checkFlight();
    await tester.tap(find.byType(MugHero).first);
    await tester.pumpAndSettle();

    // Owned: the picture stays in colour while the hop plays.
    store.mark(id, Mark.owned);
    await tester.pump();
    expect(tester.widget<MugImage>(page).greyed, isFalse);
    await tester.pump(ms(60));
    expect(tester.layers.whereType<ColorFilterLayer>(), isEmpty);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
