// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/feedback_screen.dart';

import '../helpers/bundled_fonts.dart';
import '../helpers/fake_catalog.dart';
import '../helpers/fake_outbox.dart';

/// Patrick Hand and Nunito are wider than the system font, and Finnish and
/// Swedish labels are long. Every screen is opened at the narrowest phone width
/// (360 dp) with the real fonts, and must lay out without an overflow.
void main() {
  // The build with sponsoring, whatever the define says.
  setUp(() => AppConfig.debugSponsors = true);
  tearDown(() => AppConfig.debugSponsors = null);

  // A build with the feedback form, on a fake outbox.
  setUp(() {
    AppConfig.debugRelayUrl = Uri.parse('https://relay.example');
    FeedbackScreen.debugOutbox = FakeOutbox();
    answerPhoneModel();
  });
  tearDown(() {
    AppConfig.debugRelayUrl = null;
    FeedbackScreen.debugOutbox = null;
  });

  setUpAll(loadBundledFonts);
  tearDown(() => L10n.setLanguage('en'));

  final routes = {
    'Shelf': AppRoutes.shelf,
    'Not yet owned': AppRoutes.missing,
    'Overview': AppRoutes.overview,
    'Settings': AppRoutes.settings,
    'safe': AppRoutes.safe,
    'pictures': AppRoutes.pictures,
    'look': AppRoutes.look,
    'my mugs': AppRoutes.myMugs,
    'Scenery': AppRoutes.scenery,
    'Sponsors': AppRoutes.sponsors,
    'About': AppRoutes.about,
    'Feedback form': AppRoutes.feedback,
    "What's new": AppRoutes.whatsNew,
    'Mug detail': AppRoutes.mug('vd-1991-lantern'),
  };

  testWidgets('the check does see an overflow (control)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SizedBox(
            width: 60,
            child: Row(children: [Text('Samlingen er komplett!')]),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNotNull);
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    for (final entry in routes.entries) {
      testWidgets('${entry.key} fits 360 dp in $language', (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final catalog = sampleCatalog();
        await tester.pumpWidget(
          MukihyllyApp(
            repository: fakeRepository(catalog: catalog),
            collection: fakeCollection(
              settings: AppSettings(language: language),
              entries: {
                for (final mug in catalog.mugs.take(5))
                  mug.id: CollectionEntry(
                    mark: Mark.owned,
                    added: DateTime(2026, 12, 1),
                  ),
              },
            ),
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(entry.value);
        await tester.pumpAndSettle();

        if (entry.value == AppRoutes.feedback) {
          expect(find.byType(TextField), findsNWidgets(2));
        }
        // A RenderFlex overflow is reported as an exception.
        expect(tester.takeException(), isNull);
      });
    }
  }
}
