import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/logic/shelf_whimsy.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_squirrel.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// Writes pictures of the shelf whimsy (plant, seasons, squirrel) on a
/// 360 x 740 dp phone, for a person to look at. Only runs when
/// `WHIMSY_SHOTS` names a folder:
///
///     WHIMSY_SHOTS=/some/folder flutter test test/ui/whimsy_shelf_shots_test.dart
void main() {
  final out = Platform.environment['WHIMSY_SHOTS'];
  final skip = out == null
      ? 'set WHIMSY_SHOTS to a folder to write shots'
      : null;
  setUpAll(loadBundledFonts);
  setUp(() => BookGag.enabled = false);
  tearDown(() {
    BookGag.enabled = null;
    ShelfSeason.now = DateTime.now;
  });

  Catalog catalogOf(int n) => Catalog(
    version: 1,
    mugs: [for (var i = 0; i < n; i++) Mug(id: 'g$i', name: 'Mug ${i + 1}')],
  );

  Future<GlobalKey> open(
    WidgetTester tester, {
    required DateTime date,
    int mugs = 4,
    DateTime? added,
    AppSettings settings = const AppSettings(),
    bool toEnd = false,
    bool settle = true,
  }) async {
    ShelfSeason.now = () => date;
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final catalog = mugs == 4 ? sampleCatalog() : catalogOf(mugs);
    final ids = mugs == 4
        ? [
            'vd-1998-kettle',
            'sb-2005-lighthouse',
            'vd-1991-lantern',
            'sb-2009-sailboat',
          ]
        : [for (var i = 0; i < mugs; i++) 'g$i'];
    final store = fakeCollection(
      entries: {
        for (final id in ids)
          id: CollectionEntry(
            mark: Mark.owned,
            added: added ?? DateTime(2026, 1, 1),
          ),
      },
      settings: settings,
    );
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MukihyllyApp(
          repository: fakeRepository(catalog: catalog),
          collection: store,
        ),
      ),
    );
    if (!settle) {
      await tester.pump();
      return key;
    }
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();
    if (toEnd) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -9000));
      await tester.pumpAndSettle();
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

  for (final (name, date) in [
    ('winter', DateTime(2027, 1, 15)),
    ('spring', DateTime(2027, 5, 10)),
    ('autumn', DateTime(2026, 10, 5)),
    ('summer', DateTime(2026, 7, 1)),
  ]) {
    testWidgets('season $name', skip: skip != null, (tester) async {
      final key = await open(
        tester,
        date: date,
        settings: const AppSettings(plantLeaves: 1),
      );
      await shot(tester, key, 'shelf-season-$name');
    });
  }

  testWidgets('winter, dark theme', skip: skip != null, (tester) async {
    final key = await open(
      tester,
      date: DateTime(2027, 1, 15),
      settings: const AppSettings(theme: ThemeSetting.dark, plantLeaves: 1),
    );
    await shot(tester, key, 'shelf-season-winter-dark');
  });

  for (final n in [0, 3, 6, 10]) {
    testWidgets('plant with $n leaves', skip: skip != null, (tester) async {
      // Enough mugs for the leaves: ten for each, and the flower at a hundred.
      final mugs = n == 0 ? 5 : n * 10;
      final key = await open(
        tester,
        date: DateTime(2026, 7, 1),
        mugs: mugs,
        settings: AppSettings(plantLeaves: n),
        toEnd: true,
      );
      await shot(tester, key, 'shelf-plant-$n');
    });
  }

  testWidgets('squirrel visit', skip: skip != null, (tester) async {
    final key = await open(
      tester,
      date: DateTime(2026, 12, 21),
      added: DateTime(2026, 12, 21),
      settle: false,
    );
    // The visit runs once: slides in, bites, slips away.
    expect(find.byType(ShelfSquirrel), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await shot(tester, key, 'shelf-squirrel-1');
    await tester.pump(const Duration(milliseconds: 400));
    await shot(tester, key, 'shelf-squirrel-2');
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, key, 'shelf-squirrel-3');
    await tester.pumpAndSettle();
  });
}
