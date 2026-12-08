// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/treat_store.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_review_gateway.dart';

final SceneInfo treatScene = treatScenes.first;

Map<String, CollectionEntry> owned(int count) => {
  for (var i = 0; i < count; i++)
    'mug-$i': CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
};

class Pumped {
  Pumped(this.collection, this.reviews, this.treat);

  final CollectionStore collection;
  final FakeReviewGateway reviews;
  final TreatStore treat;
}

Future<Pumped> pumpApp(
  WidgetTester tester, {
  int ownedMugs = 0,
  AppSettings settings = const AppSettings(),
  bool withTreat = true,
}) async {
  tester.view.physicalSize = const Size(800, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final collection = fakeCollection(
    settings: settings,
    entries: owned(ownedMugs),
  );
  final reviews = FakeReviewGateway();
  final treat = TreatStore(
    collection: collection,
    reviews: reviews,
    now: () => DateTime(2026, 12, 3, 10),
  );
  addTearDown(treat.dispose);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: collection,
      treat: withTreat ? treat : null,
    ),
  );
  await tester.pumpAndSettle();
  return Pumped(collection, reviews, treat);
}

NavigatorState navigator(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator));

Future<void> open(WidgetTester tester, String route) async {
  navigator(tester).pushNamed(route);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Scenery shows the rule and the progress before the unlock', (
    tester,
  ) async {
    // First run on 1 Dec, today is 3 Dec: 12 days left. Four owned mugs.
    await pumpApp(
      tester,
      ownedMugs: 4,
      settings: AppSettings(firstRun: DateTime(2026, 12, 1)),
    );
    await open(tester, AppRoutes.scenery);

    final line = Strings.treatProgress(
      mugs: 4,
      mugsNeeded: 10,
      daysLeft: 12,
      daysNeeded: 14,
    );
    expect(find.text(line), findsOneWidget);
    expect(find.text(treatScene.title), findsOneWidget);
    // Nothing to tap on the locked line: it is not the Thanks link either.
    final tile = tester.widget<ListTile>(
      find.ancestor(of: find.text(line), matching: find.byType(ListTile)),
    );
    expect(tile.onTap, isNull);
  });

  testWidgets('after the unlock the scene is a normal choice', (tester) async {
    final p = await pumpApp(tester, ownedMugs: 10);
    await open(tester, AppRoutes.scenery);

    expect(
      find.textContaining('to unlock a scene', findRichText: true),
      findsNothing,
    );
    await tester.tap(find.byKey(ValueKey(treatScene.id)));
    await tester.pumpAndSettle();
    expect(p.collection.value.settings.scenery, treatScene.id);
  });

  testWidgets('the unlock note shows once on the home screen', (tester) async {
    final p = await pumpApp(tester, ownedMugs: 10);

    expect(find.text(Strings.treatReady(treatScene.title)), findsOneWidget);
    expect(p.collection.value.settings.treatMessageShown, isTrue);
    expect(p.reviews.requests, 0);

    // Let the note go, then come back to a new home screen: no second note.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text(Strings.treatReady(treatScene.title)), findsNothing);
    await open(tester, AppRoutes.settings);
    navigator(tester).pop();
    await tester.pumpAndSettle();
    expect(find.text(Strings.treatReady(treatScene.title)), findsNothing);
  });

  testWidgets('no note and no unlock without a treat store (default)', (
    tester,
  ) async {
    final p = await pumpApp(tester, ownedMugs: 10, withTreat: false);

    expect(find.text(Strings.treatReady(treatScene.title)), findsNothing);
    expect(p.collection.value.settings.treatUnlocked, isFalse);
  });

  testWidgets('the request comes at the start, not from the support screen', (
    tester,
  ) async {
    final p = await pumpApp(
      tester,
      settings: AppSettings(
        firstRun: DateTime(2026, 12, 1),
        treatUnlocked: true,
        treatMessageShown: true,
        unlockedScenes: [treatScene.id],
      ),
    );
    // The start after the note: asked once, after the first frame.
    expect(p.reviews.requests, 1);

    await open(tester, AppRoutes.thanks);
    await tester.pumpAndSettle();
    expect(p.reviews.requests, 1);

    navigator(tester).pop();
    await tester.pumpAndSettle();
    await open(tester, AppRoutes.thanks);
    expect(p.reviews.requests, 1);
  });

  testWidgets('the start is not delayed: nothing runs before the first frame', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final collection = fakeCollection(entries: owned(10));
    final reviews = FakeReviewGateway();
    final treat = TreatStore(collection: collection, reviews: reviews);
    addTearDown(treat.dispose);

    // Built, but the app has not run a frame yet.
    expect(collection.value.settings.firstRun, isNull);
    expect(collection.value.settings.treatUnlocked, isFalse);

    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: collection,
        treat: treat,
      ),
    );
    await tester.pumpAndSettle();
    expect(collection.value.settings.firstRun, isNotNull);
  });
}
