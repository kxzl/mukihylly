import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/settings/setting_row.dart';
import 'package:mukihylly/ui/screens/settings/setting_segments.dart';
import 'package:mukihylly/ui/widgets/late_night_host.dart';
import 'package:mukihylly/ui/widgets/copies_tower.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';
import 'helpers.dart';

/// Writes a picture of each batch 2 easter egg in its revealed state at the
/// Normal size on a 360 x 740 dp phone. Only runs when `EASTER_EGG_SHOTS_2`
/// names a folder:
///
///     EASTER_EGG_SHOTS_2=/some/folder flutter test test/ui/easter_eggs_2/shots_test.dart
void main() {
  final out = Platform.environment['EASTER_EGG_SHOTS_2'];
  final skip = out == null
      ? 'set EASTER_EGG_SHOTS_2 to a folder to write shots'
      : null;
  setUpAll(loadBundledFonts);
  tearDown(() {
    BookGag.now = DateTime.now;
    BookGag.enabled = null;
    LateNightHost.enabled = null;
    LateNightHost.reset();
  });

  CollectionEntry owned([int copies = 0]) => CollectionEntry(
    mark: Mark.owned,
    added: DateTime(2026, 12, 1),
    duplicates: copies,
  );

  Future<void> start(
    WidgetTester tester,
    GlobalKey key, {
    Map<String, CollectionEntry>? entries,
    String? route,
    List<String>? sponsors,
    Size size = const Size(360, 740),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final refresh = await refreshWithSponsors(tester, sponsors);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          refresh: refresh,
          collection: fakeCollection(entries: entries ?? const {}),
        ),
      ),
    );
    if (route != null) {
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(route);
    }
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, GlobalKey key, String name) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    expect(tester.takeException(), isNull);
  }

  final twelve = {
    for (final id in sampleCatalog().mugs.map((m) => m.id)) id: owned(),
  };

  testWidgets('1 late night', skip: skip != null, (tester) async {
    final key = GlobalKey();
    LateNightHost.enabled = true;
    BookGag.enabled = true;
    BookGag.now = () => DateTime(2026, 12, 21, 2, 40);
    await start(tester, key, entries: twelve);
    await tester.pump(LateNightHost.delay + const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(Strings.lateNight), findsOneWidget);
    await shot(tester, key, '1-late-night');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    await tester.pumpAndSettle();
    // A page change: late at night the cat is always the one on the next page.
    await tester.tap(find.text(Strings.tabMissing));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.tabShelf));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent * 0.6);
    await tester.pumpAndSettle();
    await shot(tester, key, '1b-late-night-cat');
  });

  testWidgets('2 settings answer', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(tester, key, route: AppRoutes.settings);
    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is SettingRow && w.title == Strings.motionTitle,
        ),
        matching: find.widgetWithText(SettingSegment, Strings.motionReduced),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(Strings.answerStill), findsOneWidget);
    await shot(tester, key, '2-settings-answer');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    await tester.pumpAndSettle();
  });

  testWidgets('3 copies tower', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(
      tester,
      key,
      entries: {'vd-1991-lantern': owned(10)},
      route: AppRoutes.mug('vd-1991-lantern'),
    );
    await tester.ensureVisible(find.byType(CopiesTower));
    await tester.pumpAndSettle();
    await shot(tester, key, '3-copies-tower');
  });

  testWidgets('4 sticker peel', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(tester, key, entries: twelve);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text(Strings.tabShelf));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pump(const Duration(milliseconds: 330));
    await shot(tester, key, '4-sticker-peel');
    await tester.pumpAndSettle();
  });

  testWidgets('5 sparkle sky', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(tester, key, entries: twelve);
    await tester.tapAt(const Offset(190, 170));
    await tester.pump(const Duration(milliseconds: 110));
    await shot(tester, key, '5-sparkle-sky');
    await tester.pumpAndSettle();
  });

  testWidgets('6 sponsors', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(
      tester,
      key,
      entries: twelve,
      sponsors: ['Anna Berg', 'Bob', 'Ørjan Å. Lund'],
    );
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    await shot(tester, key, '6-sponsor-signatures');
  });

  testWidgets('7 name here', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(tester, key, entries: twelve);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    await shot(tester, key, '7-your-name-here');
  });
}
