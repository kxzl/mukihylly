// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../helpers/fake_catalog.dart';

void main() {
  // The test font is wider than a phone font, so this is a hard case for a
  // 360 dp screen. Nothing may overflow.
  for (final route in [AppRoutes.shelf, AppRoutes.missing]) {
    testWidgets('the full home screen $route lays out at 360 dp', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushReplacementNamed(route);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final label in [Strings.tabShelf, Strings.tabMissing]) {
        final rect = tester.getRect(find.widgetWithText(PencilChip, label));
        expect(rect.left, greaterThanOrEqualTo(0), reason: label);
        expect(rect.right, lessThanOrEqualTo(360), reason: label);
      }
    });
  }
}
