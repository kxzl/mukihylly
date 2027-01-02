import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/catalog_refresh_scope.dart';
import 'package:mukihylly/ui/screens/settings/catalog_row.dart';

import '../../../helpers/fake_host.dart';
import '../../../helpers/wait_for.dart';

void main() {
  late Directory temp;
  late FakeHost host;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('catalog_row_test');
    host = FakeHost();
    final catalog = catalogBytes(2);
    host.publish(manifestBytes(catalog: catalog), catalog: catalog);
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Future<CatalogRefresh> pumpRow(
    WidgetTester tester, {
    http.Client Function()? client,
    String url = manifestUrl,
  }) async {
    final repository = CatalogRepository(
      cache: CatalogCache(() async => temp),
      loadBundled: () async =>
          File('assets/catalog/sample.json').readAsBytesSync(),
    );
    await tester.runAsync(repository.load);
    final refresh = CatalogRefresh(
      repository: repository,
      manifestUrl: url,
      newClient: client ?? host.client,
    );
    addTearDown(refresh.dispose);
    await tester.pumpWidget(
      CatalogRefreshScope(
        refresh: refresh,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CatalogRow()),
        ),
      ),
    );
    return refresh;
  }

  Future<void> tapRow(WidgetTester tester, CatalogRefresh refresh) async {
    // The check does file I/O, so the tap and the wait run in the real zone.
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('catalog-row-check')));
      await refresh.checkNow();
    });
    await tester.pump();
  }

  testWidgets('says Check for new mugs before any check', (tester) async {
    await pumpRow(tester);

    expect(find.text(Strings.catalogTitle), findsOneWidget);
    expect(find.text(Strings.catalogCheck), findsOneWidget);
  });

  testWidgets('shows Updated to <date> after a new catalog', (tester) async {
    final refresh = await pumpRow(tester);

    await tapRow(tester, refresh);

    // The date in the language's own form, not as sent (2026-12-02).
    expect(
      find.text(Strings.catalogUpdatedTo(Strings.date(DateTime(2026, 12, 2)))),
      findsOneWidget,
    );
  });

  testWidgets('shows Up to date when nothing is new', (tester) async {
    final refresh = await pumpRow(tester);
    await tapRow(tester, refresh);

    await tapRow(tester, refresh);

    expect(find.text(Strings.catalogUpToDate), findsOneWidget);
  });

  testWidgets('shows the error when the check fails', (tester) async {
    host.failing['/data/manifest.json'] = 500;
    final refresh = await pumpRow(tester);

    await tapRow(tester, refresh);

    expect(find.text(Strings.catalogLoadFailed), findsOneWidget);
  });

  testWidgets('says to update the app for a newer format', (tester) async {
    host.publish(manifestBytes(schema: 2));
    final refresh = await pumpRow(tester);

    await tapRow(tester, refresh);

    expect(find.text(Strings.catalogNeedsNewApp), findsOneWidget);
  });

  testWidgets('says so when the build has no catalog address', (tester) async {
    final refresh = await pumpRow(tester, url: '');

    await tapRow(tester, refresh);

    expect(find.text(Strings.catalogNoSource), findsOneWidget);
  });

  testWidgets('shows Checking and ignores taps while a check runs', (
    tester,
  ) async {
    final answer = Completer<http.StreamedResponse>();
    var requests = 0;
    final refresh = await pumpRow(
      tester,
      client: () => _SlowClient(answer, () => requests++),
    );

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('catalog-row-check')));
      // The check reads its files first: wait for the request itself.
      await waitFor(() => requests == 1, reason: 'the manifest request');
    });
    await tester.pump();
    expect(find.text(Strings.catalogChecking), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('catalog-row-check')));
    await tester.pump();
    expect(requests, 1);

    answer.complete(http.StreamedResponse(const Stream.empty(), 500));
    await tester.runAsync(refresh.checkNow);
    await tester.pump();
    expect(find.text(Strings.catalogLoadFailed), findsOneWidget);
  });

  testWidgets('an error is in the language of the app, also after a change', (
    tester,
  ) async {
    addTearDown(() => L10n.setLanguage('en'));
    final refresh = await pumpRow(
      tester,
      client: () => MockClient((_) async => http.Response('', 500)),
    );
    await tapRow(tester, refresh);
    final english = Strings.catalogLoadFailed;
    expect(find.text(english), findsOneWidget);

    L10n.setLanguage('nb');
    // The app rebuilds every widget after a language change.
    tester.element(find.byType(CatalogRow)).markNeedsBuild();
    await tester.pump();

    expect(Strings.catalogLoadFailed, isNot(english));
    expect(find.text(english), findsNothing);
    expect(find.text(Strings.catalogLoadFailed), findsOneWidget);
  });

  testWidgets('a check does not rebuild the widgets around the row', (
    tester,
  ) async {
    final refresh = await pumpRow(tester);
    var builds = 0;
    await tester.pumpWidget(
      CatalogRefreshScope(
        refresh: refresh,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                Builder(
                  builder: (_) {
                    builds++;
                    return const SizedBox();
                  },
                ),
                const CatalogRow(),
              ],
            ),
          ),
        ),
      ),
    );
    final before = builds;

    await tapRow(tester, refresh);

    expect(builds, before);
  });
}

/// A server that answers when the test says so.
class _SlowClient extends http.BaseClient {
  _SlowClient(this.answer, this.onRequest);

  final Completer<http.StreamedResponse> answer;
  final void Function() onRequest;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    onRequest();
    return answer.future;
  }
}
