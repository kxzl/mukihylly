import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_host.dart';
import '../helpers/wait_for.dart';

/// A phone with a catalog address whose internet is off until [online].
class _Phone {
  _Phone() : dir = Directory.systemTemp.createTempSync('first-start') {
    final catalog = catalogBytes(2);
    host.publish(manifestBytes(catalog: catalog), catalog: catalog);
  }

  final Directory dir;
  final FakeHost host = FakeHost();
  bool online = false;

  late final CatalogRepository repository = CatalogRepository.fromConfig(
    catalogUrl: manifestUrl,
    cache: CatalogCache(() async => dir),
  );

  late final CatalogRefresh refresh = CatalogRefresh(
    repository: repository,
    manifestUrl: manifestUrl,
    newClient: () => online
        ? host.client()
        : MockClient((_) async => throw http.ClientException('offline')),
  );

  File get cached => File('${dir.path}/catalog/catalog.json');

  /// Starts the app as `main` does: the local read, then the daily check.
  Future<CollectionStore> start(
    WidgetTester tester, {
    Map<String, CollectionEntry> entries = const {},
    String language = 'en',
  }) async {
    tester.view
      ..physicalSize = const Size(822, 1782)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = fakeCollection(
      entries: entries,
      settings: AppSettings(language: language),
    );
    await tester.pumpWidget(
      MukihyllyApp(repository: repository, refresh: refresh, collection: store),
    );
    await tester.runAsync(() async {
      await repository.load();
      await refresh.checkDaily();
    });
    await tester.pumpAndSettle();
    return store;
  }
}

final Finder retry = find.byKey(const ValueKey('catalog-retry'));

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => L10n.setLanguage('en'));

  testWidgets('left open, the page asks again by itself and says nothing', (
    tester,
  ) async {
    final phone = _Phone();
    await phone.start(tester);
    var requests = 0;
    phone.refresh.addListener(() {
      if (phone.refresh.state.phase == RefreshPhase.running) requests++;
    });
    phone.online = true;
    await tester.pump(const Duration(seconds: 29));
    expect(phone.host.requests, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    await pumpUntil(
      tester,
      () => phone.repository.value.catalog != null,
      reason: 'the list, with no tap',
    );
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(requests, 0, reason: 'no "getting" line for a quiet check');
  });

  for (final language in L10n.supported) {
    testWidgets('first start without internet ($language): no made-up mugs, '
        'it says why, with Try again', (tester) async {
      final phone = _Phone();
      await phone.start(tester, language: language);
      expect(phone.repository.value.catalog, isNull);

      void says() {
        expect(find.text(Strings.firstListNeedsInternet), findsOneWidget);
        expect(retry, findsOneWidget);
        expect(find.textContaining('Lantern'), findsNothing);
        expect(tester.takeException(), isNull);
      }

      says();
      // The way to a saved copy is on the page.
      expect(find.text(Strings.navSettings), findsOneWidget);
      await _tab(tester, Strings.tabMissing);
      says();
      await _tab(tester, Strings.navOverview);
      says();
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.find);
      await tester.pumpAndSettle();
      says();
    });
  }

  testWidgets('Try again fills the pages without a restart', (tester) async {
    final phone = _Phone();
    await phone.start(tester);
    phone.online = true;
    await tester.tap(retry);
    await pumpUntil(
      tester,
      () => phone.repository.value.catalog != null,
      reason: 'the list',
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.firstListNeedsInternet), findsNothing);
    expect(find.text(Strings.addFirstTitle), findsOneWidget);
    await _tab(tester, Strings.tabMissing);
    expect(find.textContaining('Fresh Mug'), findsWidgets);
  });

  testWidgets('coming back to the front tries by itself', (tester) async {
    final phone = _Phone();
    await phone.start(tester);
    phone.online = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpUntil(
      tester,
      () => phone.repository.value.catalog != null,
      reason: 'the list',
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.addFirstTitle), findsOneWidget);
  });

  testWidgets('with a saved list, offline works as before', (tester) async {
    final phone = _Phone();
    phone.cached.parent.createSync(recursive: true);
    phone.cached.writeAsBytesSync(catalogBytes(2));
    await phone.start(tester);
    expect(find.text(Strings.firstListNeedsInternet), findsNothing);
    expect(find.text(Strings.addFirstTitle), findsOneWidget);
  });

  testWidgets('marks on sample mugs are kept, not counted and not shown', (
    tester,
  ) async {
    final phone = _Phone();
    final store = await phone.start(
      tester,
      entries: {
        'vd-1991-lantern': CollectionEntry(
          mark: Mark.owned,
          added: DateTime(2026, 12, 1),
        ),
      },
    );
    expect(find.text(Strings.mugCount(1)), findsNothing);
    expect(find.text(Strings.firstListMarksKept), findsOneWidget);
    phone.online = true;
    await tester.tap(retry);
    await pumpUntil(
      tester,
      () => phone.repository.value.catalog != null,
      reason: 'the list',
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.addFirstTitle), findsOneWidget);
    expect(find.text(Strings.mugCount(1)), findsNothing);
    await _tab(tester, Strings.navOverview);
    expect(tester.takeException(), isNull);
    expect(store.value.isOwned('vd-1991-lantern'), isTrue);
  });

  testWidgets('without a catalog address the sample list is there', (
    tester,
  ) async {
    final repository = CatalogRepository.fromConfig(
      catalogUrl: '',
      cache: CatalogCache(() async => Directory('/nonexistent')),
    );
    await tester.runAsync(repository.load);
    expect(repository.value.catalog?.mugs, hasLength(12));
  });

  test(
    'with no list at all, a recent check does not stop the next one',
    () async {
      final phone = _Phone()..online = true;
      addTearDown(() => phone.dir.deleteSync(recursive: true));
      await phone.refresh.checkDaily();
      expect(phone.repository.value.catalog, isNotNull);
      // The list is lost, the manifest and the time of the check are not.
      phone.cached.deleteSync();
      final again = CatalogRepository.fromConfig(
        catalogUrl: manifestUrl,
        cache: CatalogCache(() async => phone.dir),
      );
      final refresh = CatalogRefresh(
        repository: again,
        manifestUrl: manifestUrl,
        newClient: phone.host.client,
      );
      await refresh.checkDaily();
      expect(again.value.catalog, isNotNull);
    },
  );
}
