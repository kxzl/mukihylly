// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/settings/pictures_row.dart';

import '../helpers/fake_catalog.dart';

/// The pages and texts of a build with and without catalog pictures.
void main() {
  // The build with sponsoring, whatever the define says.
  setUp(() => AppConfig.debugSponsors = true);
  tearDown(() => AppConfig.debugSponsors = null);

  tearDown(() => AppConfig.debugCatalogPictures = null);

  Future<void> pumpAt(WidgetTester tester, String route) async {
    tester.view.physicalSize = const Size(1080, 12000);
    addTearDown(tester.view.reset);
    final store = fakeCollection();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(route);
    await tester.pumpAndSettle();
  }

  for (final pictures in [true, false]) {
    group('catalog pictures: $pictures', () {
      setUp(() => AppConfig.debugCatalogPictures = pictures);

      testWidgets('the downloads page and its Settings line', (tester) async {
        await pumpAt(tester, AppRoutes.settings);
        expect(
          find.text(Strings.picturesPageTitle),
          pictures ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(Strings.scenesPageState),
          pictures ? findsNothing : findsOneWidget,
        );

        await pumpAt(tester, AppRoutes.pictures);
        expect(
          find.byType(PicturesRow),
          pictures ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(Strings.picturesTitle),
          pictures ? findsOneWidget : findsNothing,
        );
      });

      testWidgets('About', (tester) async {
        await pumpAt(tester, AppRoutes.about);
        expect(
          Strings.aboutParagraphs.contains(Strings.aboutPictures),
          pictures,
        );
        expect(
          find.text(Strings.aboutReport),
          pictures ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(Strings.aboutContact),
          pictures ? findsNothing : findsOneWidget,
        );
      });

      testWidgets('the sponsors page', (tester) async {
        await pumpAt(tester, AppRoutes.sponsors);
        expect(
          find.text(Strings.sponsorsIntro),
          pictures ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(Strings.sponsorsIntroNoPictures),
          pictures ? findsNothing : findsOneWidget,
        );
      });
    });
  }
}
