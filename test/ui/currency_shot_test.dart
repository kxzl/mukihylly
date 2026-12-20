import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';

/// Writes a picture of a mug detail page that shows a EUR value with its NOK
/// conversion, for a person to look at. Only runs when `CURRENCY_SHOT` names a
/// folder:
///
///     CURRENCY_SHOT=/some/folder flutter test test/ui/currency_shot_test.dart
void main() {
  final out = Platform.environment['CURRENCY_SHOT'];
  setUpAll(loadBundledFonts);

  testWidgets('mug detail with a converted value', skip: out == null, (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = fakeCollection(
      settings: const AppSettings(currency: DisplayCurrency.nok),
      entries: {
        'vd-1991-lantern': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
          value: 20,
          currency: 'EUR',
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
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    // Scroll to the foot of the page, where the value row is.
    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/mug-detail-converted.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
    expect(find.text('€20 (about NOK 232)'), findsOneWidget);
  });
}
