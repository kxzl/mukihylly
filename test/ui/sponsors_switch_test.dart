import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/about_screen.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_colophon.dart';
import 'package:mukihylly/ui/screens/sponsors_screen.dart';
import 'package:mukihylly/ui/screens/thanks/link_block.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_host.dart';

/// The app of a build with and without sponsoring (`MUKI_SPONSORS`).
void main() {
  tearDown(() => AppConfig.debugSponsors = null);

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

  test('the build says whether there is sponsoring', () {
    expect(
      AppConfig.sponsors,
      const bool.fromEnvironment('MUKI_SPONSORS', defaultValue: true),
    );
  });

  for (final sponsors in [true, false]) {
    group('sponsors: $sponsors', () {
      setUp(() => AppConfig.debugSponsors = sponsors);
      final shown = sponsors ? findsOneWidget : findsNothing;

      testWidgets('the Settings line', (tester) async {
        await pumpAt(tester, AppRoutes.settings);
        expect(find.text(Strings.sponsorsTitle), shown);
        expect(find.text(Strings.sponsorsState), shown);
        expect(find.text(Strings.aboutTitle), findsOneWidget);
      });

      testWidgets('About: the button, and the source link stays', (
        tester,
      ) async {
        await pumpAt(tester, AppRoutes.about);
        expect(find.byType(AboutScreen), findsOneWidget);
        expect(find.text(Strings.sponsorsTitle), shown);
        final links = tester
            .widgetList<LinkBlock>(find.byType(LinkBlock))
            .map((l) => l.url)
            .toList();
        expect(links, [
          AppConfig.sourceUrl,
          AppConfig.reportUrl,
          '${AppConfig.contactMailUri()}',
        ]);
      });

      testWidgets('the route', (tester) async {
        await pumpAt(tester, AppRoutes.sponsors);
        expect(find.byType(SponsorsScreen), shown);
        expect(find.text(Strings.sponsorsBecome), shown);
      });

      testWidgets('the end of a long shelf', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: ShelfColophon()),
          ),
        );
        expect(find.text(Strings.colophonFin), findsOneWidget);
        expect(find.text(Strings.sponsorsNameHere), shown);
        expect(find.text(Strings.sponsorsNameHereMore), shown);
      });

      test('the list is downloaded and read only with sponsoring', () async {
        final temp = Directory.systemTemp.createTempSync('sponsors_switch');
        addTearDown(() => temp.deleteSync(recursive: true));
        final host = FakeHost();
        final list = Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'schema': 1,
              'sponsors': [
                {'name': 'Anna'},
              ],
            }),
          ),
        );
        final catalog = catalogBytes(2);
        host.publish(
          manifestBytes(catalog: catalog, sponsors: list),
          catalog: catalog,
          sponsors: list,
        );
        final cache = CatalogCache(() async => temp);
        CatalogRefresh refresh() => CatalogRefresh(
          repository: CatalogRepository(
            cache: cache,
            loadBundled: () async =>
                File('assets/catalog/sample.json').readAsBytesSync(),
          ),
          manifestUrl: manifestUrl,
          newClient: host.client,
        );
        final first = refresh();
        await first.checkNow();
        expect(host.count('sponsors.json'), sponsors ? 1 : 0);
        expect(first.sponsors.names, sponsors ? ['Anna'] : isEmpty);

        // A list left on the phone by the other build is not read.
        await cache.writeSponsors(list);
        final second = refresh();
        await second.restore();
        expect(second.sponsors.names, sponsors ? ['Anna'] : isEmpty);
      });
    });
  }
}
