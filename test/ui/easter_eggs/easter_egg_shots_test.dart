import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/widgets/anniversary_host.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

/// Writes a picture of each easter egg in its revealed state at the Normal
/// size on a 360 x 740 dp phone, for a person to look at. Only runs when
/// `EASTER_EGG_SHOTS` names a folder:
///
///     EASTER_EGG_SHOTS=/some/folder flutter test test/ui/easter_eggs/easter_egg_shots_test.dart
void main() {
  final out = Platform.environment['EASTER_EGG_SHOTS'];
  final skip = out == null
      ? 'set EASTER_EGG_SHOTS to a folder to write shots'
      : null;
  setUpAll(loadBundledFonts);
  tearDown(() {
    AnniversaryHost.enabled = null;
    AnniversaryHost.now = DateTime.now;
    AnniversaryHost.reset();
  });

  CollectionEntry owned(DateTime added, {OwnedSince? since}) => CollectionEntry(
    mark: Mark.owned,
    added: added,
    since: since ?? const OwnedSince.app(),
  );

  Future<void> start(
    WidgetTester tester,
    GlobalKey key,
    Map<String, CollectionEntry> entries, {
    String? route,
  }) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(entries: entries),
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
    for (final id in sampleCatalog().mugs.map((m) => m.id))
      id: owned(DateTime(2026, 12, 1)),
  };

  testWidgets('1 sign back', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(tester, key, twelve);
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text(Strings.appName));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(SwingSign.flipTime);
    await shot(tester, key, '1-sign-back');
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('2 on this day slip', skip: skip != null, (tester) async {
    AnniversaryHost.enabled = true;
    AnniversaryHost.now = () => DateTime(2026, 12, 20, 9);
    final key = GlobalKey();
    await start(tester, key, {
      ...twelve,
      'vd-1998-kettle': owned(
        DateTime(2026, 12, 1),
        since: OwnedSince.exact(DateTime(2023, 12, 20)),
      ),
    });
    await tester.pump(
      AnniversaryHost.delay + const Duration(milliseconds: 100),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('years ago today'), findsOneWidget);
    await shot(tester, key, '2-on-this-day');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    await tester.pumpAndSettle();
  });

  testWidgets('3 stamp on the Owned slip', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(tester, key, {
      for (var i = 0; i < 24; i++) 'other-$i': owned(DateTime(2026, 12, 1)),
    }, route: AppRoutes.mug('vd-1991-lantern'));
    await tester.tap(find.byKey(const ValueKey('mark-owned')));
    await tester.pump();
    // The slip rises, then the stamp comes down: a frame for each.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No. 25'), findsOneWidget);
    await shot(tester, key, '3-stamp');
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    await tester.pumpAndSettle();
  });

  testWidgets('4 colophon', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(tester, key, twelve);
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    await shot(tester, key, '4-colophon');
  });

  testWidgets('5 bookplate', skip: skip != null, (tester) async {
    final key = GlobalKey();
    await start(tester, key, twelve);
    final gesture = await tester.startGesture(const Offset(180, 500));
    await gesture.moveBy(const Offset(0, 30));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(Strings.bookplateTitle), findsOneWidget);
    await shot(tester, key, '5-bookplate');
    await gesture.up();
    await tester.pumpAndSettle();
  });
}
