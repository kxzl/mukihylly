import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/owned_since.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// Writes pictures of the owned-since row and sheet at the Normal size on a
/// 360 x 740 dp phone, for a person to look at. Only runs when
/// `OWNED_SINCE_SHOTS` names a folder:
///
///     OWNED_SINCE_SHOTS=/some/folder flutter test test/ui/owned_since_shots_test.dart
void main() {
  final out = Platform.environment['OWNED_SINCE_SHOTS'];
  final skip = out == null
      ? 'set OWNED_SINCE_SHOTS to a folder to write shots'
      : null;
  setUpAll(loadBundledFonts);

  testWidgets('owned since: detail, sheet, year only', skip: skip != null, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection(
      entries: {
        'vd-1991-lantern': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 18),
        ),
      },
    );
    final key = GlobalKey();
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
        .pushReplacementNamed(AppRoutes.mug('vd-1991-lantern'));
    await tester.pumpAndSettle();

    Future<void> shot(String name) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    final edit = find.byKey(const ValueKey('owned-since-edit'));
    await tester.scrollUntilVisible(
      edit,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(edit);
    await tester.pumpAndSettle();
    await shot('1-detail-before');

    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('owned-year')));
    await tester.pumpAndSettle();
    final year = find.byKey(const ValueKey('owned-year-2015'));
    await tester.dragUntilVisible(
      year,
      find.byKey(const ValueKey('owned-year-list')),
      const Offset(0, -60),
    );
    await tester.ensureVisible(year);
    await tester.pumpAndSettle();
    await tester.tap(year);
    await tester.pumpAndSettle();
    await shot('2-sheet-year');

    await tester.tap(find.byKey(const ValueKey('owned-save')));
    await tester.pumpAndSettle();
    await shot('3-detail-year-only');
    expect(
      store.value.entryOf('vd-1991-lantern')!.since,
      const OwnedSince.inYear(2015),
    );
    expect(tester.takeException(), isNull);
  });
}
