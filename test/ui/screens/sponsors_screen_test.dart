import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/catalog_refresh_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/about_screen.dart';
import 'package:mukihylly/ui/screens/sponsors_screen.dart';
import 'package:mukihylly/ui/screens/thanks/link_block.dart';

const names = ['Anna Berg', 'Bob', 'Ørjan Å. Lund'];

Uint8List listOf(List<String> names) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'schema': 1,
      'sponsors': [
        for (final n in names) {'name': n},
      ],
    }),
  ),
);

void main() {
  // The build with sponsoring, whatever the define says.
  setUp(() => AppConfig.debugSponsors = true);
  tearDown(() => AppConfig.debugSponsors = null);

  // About the pictures: the build that has them, whatever the define says.
  setUp(() => AppConfig.debugCatalogPictures = true);
  tearDown(() => AppConfig.debugCatalogPictures = null);

  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('sponsors_screen'));
  tearDown(() {
    L10n.setLanguage('en');
    temp.deleteSync(recursive: true);
  });

  /// A refresh whose stored list holds [stored] (none: no file), restored the
  /// way the app does at start.
  Future<CatalogRefresh> refreshWith(
    WidgetTester tester,
    List<String>? stored,
  ) async {
    final cache = CatalogCache(() async => temp);
    final refresh = CatalogRefresh(
      repository: CatalogRepository(
        cache: cache,
        loadBundled: () async => Uint8List(0),
      ),
      manifestUrl: '',
    );
    addTearDown(refresh.dispose);
    await tester.runAsync(() async {
      if (stored != null) await cache.writeSponsors(listOf(stored));
      await refresh.restore();
    });
    return refresh;
  }

  Future<void> pumpPage(
    WidgetTester tester,
    CatalogRefresh refresh, {
    OpenUrl? openUrl,
    double textScale = 1,
    Size size = const Size(411, 914),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: CatalogRefreshScope(
          refresh: refresh,
          child: openUrl == null
              ? const SponsorsScreen()
              : SponsorsScreen(openUrl: openUrl),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the thank-you text, the names and the link', (
    tester,
  ) async {
    await pumpPage(tester, await refreshWith(tester, names));

    expect(
      find.byWidgetPredicate(
        (w) => w is PencilSignTitle && w.text == Strings.sponsorsTitle,
      ),
      findsOneWidget,
    );
    expect(find.text(Strings.sponsorsIntro), findsOneWidget);
    expect(find.text(Strings.sponsorsUnlocks), findsOneWidget);
    expect(find.text(Strings.sponsorsListHeading), findsOneWidget);
    for (final n in names) {
      expect(find.text(n), findsOneWidget);
    }
    expect(find.text(Strings.sponsorsEmpty), findsNothing);
    expect(find.text(Strings.sponsorsPublicOnly), findsOneWidget);
    expect(find.text(Strings.sponsorsBecome), findsOneWidget);
    expect(find.widgetWithText(SelectableText, AppConfig.sponsorUrl), findsOne);
    expect(find.byType(BookPage), findsOneWidget);
    expect(find.byType(DogEarBack), findsOneWidget);
  });

  testWidgets('has no pictures from anywhere: names are plain text', (
    tester,
  ) async {
    await pumpPage(tester, await refreshWith(tester, names));
    expect(find.byType(Image), findsNothing);
    expect(find.byType(NetworkImage), findsNothing);
  });

  testWidgets('no sponsors: a friendly empty state, the link stays', (
    tester,
  ) async {
    await pumpPage(tester, await refreshWith(tester, null));

    expect(Strings.sponsorsEmpty, 'No sponsors yet. You could be the first.');
    expect(find.text(Strings.sponsorsEmpty), findsOneWidget);
    expect(find.text(Strings.sponsorsListHeading), findsNothing);
    expect(find.text(Strings.sponsorsPublicOnly), findsNothing);
    expect(find.text(Strings.sponsorsIntro), findsOneWidget);
    expect(find.text(Strings.sponsorsBecome), findsOneWidget);
  });

  testWidgets('an empty stored list is the empty state too', (tester) async {
    await pumpPage(tester, await refreshWith(tester, const []));
    expect(find.text(Strings.sponsorsEmpty), findsOneWidget);
  });

  testWidgets('the sponsor button opens the GitHub Sponsors page', (
    tester,
  ) async {
    final opened = <Uri>[];
    await pumpPage(
      tester,
      await refreshWith(tester, names),
      openUrl: (url) async => opened.add(url),
    );
    expect(AppConfig.sponsorUrl, 'https://github.com/sponsors/kxzl');

    await tester.ensureVisible(find.text(Strings.sponsorsBecome));
    await tester.tap(find.text(Strings.sponsorsBecome));
    expect(opened, [Uri.parse(AppConfig.sponsorUrl)]);
  });

  testWidgets('a long list is built lazily', (tester) async {
    final many = [for (var i = 0; i < 400; i++) 'Sponsor number $i'];
    await pumpPage(tester, await refreshWith(tester, many));
    expect(find.text('Sponsor number 0'), findsOneWidget);
    expect(find.text('Sponsor number 399'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Sponsor number 399'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sponsor number 399'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('holds text scale 2.0 on a narrow phone', (tester) async {
    await pumpPage(
      tester,
      await refreshWith(tester, names),
      textScale: 2,
      size: const Size(360, 740),
    );
    await tester.scrollUntilVisible(
      find.text(Strings.sponsorsBecome),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(Strings.sponsorsBecome), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the About page has an entry that opens the sponsors page', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 4000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const AboutScreen(),
        onGenerateRoute: (settings) {
          opened.add(settings.name);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const SizedBox(),
          );
        },
      ),
    );
    expect(find.widgetWithText(PencilButton, Strings.sponsorsTitle), findsOne);
    await tester.tap(find.text(Strings.sponsorsTitle));
    await tester.pumpAndSettle();
    expect(opened, [AppRoutes.sponsors]);
    expect(AppRoutes.sponsors, '/settings/sponsors');
  });

  testWidgets('the route table builds the sponsors page', (tester) async {
    final route = AppRoutes.onGenerateRoute(
      const RouteSettings(name: AppRoutes.sponsors),
    );
    expect(route, isNotNull);
    expect(route!.settings.name, '/settings/sponsors');
  });

  group('in every app language', () {
    const keys = <String, String Function()>{
      'sponsorsTitle': _title,
      'sponsorsIntro': _intro,
      'sponsorsUnlocks': _unlocks,
      'sponsorsListHeading': _heading,
      'sponsorsPublicOnly': _publicOnly,
      'sponsorsEmpty': _empty,
      'sponsorsBecome': _become,
    };

    test('every text is translated, and has no em-dash', () {
      final english = {for (final e in keys.entries) e.key: e.value()};
      for (final code in L10n.supported.where((c) => c != 'en')) {
        L10n.setLanguage(code);
        for (final e in keys.entries) {
          expect(e.value(), isNot(english[e.key]), reason: '$code ${e.key}');
          expect(e.value(), isNotEmpty);
          expect(e.value(), isNot(contains('—')), reason: '$code ${e.key}');
        }
      }
    });

    testWidgets('the page shows the translated empty state', (tester) async {
      for (final code in ['nb', 'fi', 'sv']) {
        L10n.setLanguage(code);
        await pumpPage(tester, await refreshWith(tester, null));
        expect(find.text(Strings.sponsorsEmpty), findsOneWidget, reason: code);
        expect(find.text(Strings.sponsorsBecome), findsOneWidget);
      }
    });
  });
}

String _title() => Strings.sponsorsTitle;
String _intro() => Strings.sponsorsIntro;
String _unlocks() => Strings.sponsorsUnlocks;
String _heading() => Strings.sponsorsListHeading;
String _publicOnly() => Strings.sponsorsPublicOnly;
String _empty() => Strings.sponsorsEmpty;
String _become() => Strings.sponsorsBecome;
