// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/purchase_gateway.dart';
import 'package:mukihylly/data/support_store.dart';
import 'package:mukihylly/logic/tip_credits.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';
import 'package:mukihylly/ui/screens/thanks/scene_picker.dart';
import 'package:mukihylly/ui/screens/thanks/text_card.dart';
import 'package:mukihylly/ui/screens/thanks/wrap_button.dart';

import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_purchase_gateway.dart';

final SceneInfo tipScene = tipScenes.first;

class Harness {
  Harness(this.gateway, this.collection, this.support);

  final FakePurchaseGateway gateway;
  final CollectionStore collection;
  final SupportStore support;
}

Future<Harness> pumpThanks(
  WidgetTester tester, {
  FakePurchaseGateway? gateway,
  AppSettings settings = const AppSettings(),
}) async {
  tester.view.physicalSize = const Size(800, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final fake = gateway ?? FakePurchaseGateway();
  final collection = fakeCollection(settings: settings);
  final support = SupportStore(
    gateway: fake,
    collection: collection,
    saveNow: () async {},
  );
  addTearDown(support.dispose);
  addTearDown(fake.close);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: sampleCatalog()),
      collection: collection,
      support: support,
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(AppRoutes.thanks);
  await tester.pumpAndSettle();
  return Harness(fake, collection, support);
}

Finder tipButton(String name, String price) =>
    find.text(Strings.tipButton(name, price));

void main() {
  testWidgets('the store is not asked before the Thanks screen opens', (
    tester,
  ) async {
    final gateway = FakePurchaseGateway();
    final collection = fakeCollection();
    final support = SupportStore(
      gateway: gateway,
      collection: collection,
      saveNow: () async {},
    );
    addTearDown(support.dispose);
    addTearDown(gateway.close);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: collection,
        support: support,
      ),
    );
    await tester.pumpAndSettle();

    // Listening starts after the first frame; products are not asked for.
    expect(gateway.isListening, isTrue);
    expect(gateway.loadCalls, 0);
    expect(gateway.restoreCalls, 0);
    // The one quiet look for undelivered purchases happens now too.
    expect(gateway.refreshCalls, 1);
  });

  testWidgets('shows three tips with the store prices', (tester) async {
    await pumpThanks(tester);

    expect(tipButton(Strings.tipSmall, 'kr 15,00'), findsOneWidget);
    expect(tipButton(Strings.tipMedium, 'kr 35,00'), findsOneWidget);
    expect(tipButton(Strings.tipBig, 'kr 70,00'), findsOneWidget);
    expect(find.text(Strings.tipRestore), findsOneWidget);
    expect(find.text(Strings.tipsUnavailable), findsNothing);
  });

  testWidgets('the tips are secondary buttons; only Choose your scene is '
      'primary', (tester) async {
    await pumpThanks(tester);

    WrapButton button(String label) => tester.widget<WrapButton>(
      find.ancestor(of: find.text(label), matching: find.byType(WrapButton)),
    );
    expect(
      button(Strings.tipButton(Strings.tipSmall, 'kr 15,00')).primary,
      isFalse,
    );
    expect(
      button(Strings.tipButton(Strings.tipMedium, 'kr 35,00')).primary,
      isFalse,
    );
    expect(
      button(Strings.tipButton(Strings.tipBig, 'kr 70,00')).primary,
      isFalse,
    );
    expect(button(Strings.tipRestore).primary, isFalse);
    expect(
      find.byWidgetPredicate((w) => w is WrapButton && w.primary),
      findsNothing,
    );

    await tester.tap(tipButton(Strings.tipSmall, 'kr 15,00'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // close the picker, keep credit
    await tester.pumpAndSettle();
    expect(button(Strings.tipChooseScene).primary, isTrue);
    expect(
      find.byWidgetPredicate((w) => w is WrapButton && w.primary),
      findsOneWidget,
    );
  });

  testWidgets('the two intro paragraphs are printed together with one '
      'standing doodle', (tester) async {
    await pumpThanks(tester);

    final sections = find.ancestor(
      of: find.text(Strings.thanksText1),
      matching: find.byType(TextSections),
    );
    expect(sections, findsOneWidget);
    expect(find.byType(PencilNote), findsNothing);
    final doodle = find.descendant(
      of: sections,
      matching: find.byType(PencilDoodleSticker),
    );
    expect(
      tester.widget<PencilDoodleSticker>(doodle).kind,
      PencilDoodleKind.flower,
    );
    expect(
      find.descendant(of: sections, matching: find.byType(StandUp)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sections, matching: find.text(Strings.thanksText2)),
      findsOneWidget,
    );
  });

  testWidgets('a buy opens the picker, and a choice unlocks the scene', (
    tester,
  ) async {
    final h = await pumpThanks(tester);

    await tester.tap(tipButton(Strings.tipMedium, 'kr 35,00'));
    await tester.pumpAndSettle();

    expect(h.collection.value.settings.ownedTips, [TipIds.medium]);
    expect(h.gateway.completed, hasLength(1));
    expect(find.byType(ScenePicker), findsOneWidget);
    // The picker is a sticky note, not a bottom sheet.
    expect(find.byType(PencilNoteDialog), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text(Strings.tipPickerTitle), findsOneWidget);
    expect(h.collection.value.settings.unlockedScenes, isEmpty);

    await tester.tap(find.byKey(ValueKey(tipScene.id)));
    await tester.pumpAndSettle();

    expect(h.collection.value.settings.unlockedScenes, [tipScene.id]);
    expect(find.byType(ScenePicker), findsNothing);
    expect(find.text(Strings.tipSceneUnlocked(tipScene.title)), findsOneWidget);
    // The bought tier is off and thanked; the thank-you line shows.
    expect(find.text(Strings.tipOwned(Strings.tipMedium)), findsOneWidget);
    expect(find.text(Strings.tipsThankYou), findsOneWidget);
    expect(find.text(Strings.tipChooseScene), findsNothing);
    // Two tip scenes are left: tipping stays on.
    expect(find.text(Strings.tipsAllScenes), findsNothing);
  });

  testWidgets('a closed picker keeps the credit and a button to use it', (
    tester,
  ) async {
    final h = await pumpThanks(tester);
    await tester.tap(tipButton(Strings.tipSmall, 'kr 15,00'));
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(10, 10)); // the dim area closes the note
    await tester.pumpAndSettle();
    expect(find.byType(ScenePicker), findsNothing);
    expect(h.collection.value.settings.unlockedScenes, isEmpty);

    await tester.tap(find.text(Strings.tipChooseScene));
    await tester.pumpAndSettle();
    expect(find.byType(ScenePicker), findsOneWidget);

    // Back closes it too, and nothing is unlocked.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ScenePicker), findsNothing);
    expect(h.collection.value.settings.unlockedScenes, isEmpty);
  });

  testWidgets('a cancelled purchase shows a short line and changes nothing', (
    tester,
  ) async {
    final h = await pumpThanks(
      tester,
      gateway: FakePurchaseGateway(buyOutcome: PurchaseOutcome.cancelled),
    );

    await tester.tap(tipButton(Strings.tipSmall, 'kr 15,00'));
    await tester.pumpAndSettle();

    expect(find.text(Strings.tipNoticeCancelled), findsOneWidget);
    expect(find.byType(ScenePicker), findsNothing);
    expect(h.collection.value.settings.ownedTips, isEmpty);
    // The button is still there for another try.
    expect(tipButton(Strings.tipSmall, 'kr 15,00'), findsOneWidget);
  });

  testWidgets('a failed purchase shows a short line and changes nothing', (
    tester,
  ) async {
    final h = await pumpThanks(
      tester,
      gateway: FakePurchaseGateway(buyOutcome: PurchaseOutcome.failed),
    );

    await tester.tap(tipButton(Strings.tipSmall, 'kr 15,00'));
    await tester.pumpAndSettle();

    expect(find.text(Strings.tipNoticeFailed), findsOneWidget);
    expect(h.collection.value.settings.ownedTips, isEmpty);
  });

  testWidgets('a pending purchase turns its button off and says why', (
    tester,
  ) async {
    final h = await pumpThanks(
      tester,
      gateway: FakePurchaseGateway(buyOutcome: PurchaseOutcome.pending),
    );

    await tester.tap(tipButton(Strings.tipSmall, 'kr 15,00'));
    await tester.pumpAndSettle();

    expect(find.text(Strings.tipNoticePending), findsOneWidget);
    expect(find.text(Strings.tipWaiting(Strings.tipSmall)), findsOneWidget);
    final button = tester.widget<WrapButton>(
      find.ancestor(
        of: find.text(Strings.tipWaiting(Strings.tipSmall)),
        matching: find.byType(WrapButton),
      ),
    );
    expect(button.onPressed, isNull);
    expect(h.collection.value.settings.ownedTips, isEmpty);
  });

  testWidgets('earlier tips come back when the screen opens (reinstall)', (
    tester,
  ) async {
    final h = await pumpThanks(
      tester,
      gateway: FakePurchaseGateway(restoreProductIds: [TipIds.large]),
    );

    expect(h.gateway.restoreCalls, 1);
    expect(h.collection.value.settings.ownedTips, [TipIds.large]);
    expect(find.text(Strings.tipOwned(Strings.tipBig)), findsOneWidget);
    // No picker pops up for a restore, but the credit can be used.
    expect(find.byType(ScenePicker), findsNothing);
    expect(find.text(Strings.tipChooseScene), findsOneWidget);
  });

  testWidgets('the Restore button asks the store again', (tester) async {
    final h = await pumpThanks(tester);
    h.gateway.restoreProductIds = [TipIds.small];

    await tester.tap(find.text(Strings.tipRestore));
    await tester.pumpAndSettle();

    expect(h.gateway.restoreCalls, 2);
    expect(h.collection.value.settings.ownedTips, [TipIds.small]);
  });

  testWidgets('no store: one line, no tip button, no restore button', (
    tester,
  ) async {
    await pumpThanks(
      tester,
      gateway: FakePurchaseGateway(result: ProductsResult.unavailable),
    );

    expect(find.text(Strings.tipsUnavailable), findsOneWidget);
    expect(find.byType(WrapButton), findsNothing);
    expect(find.text(Strings.tipRestore), findsNothing);
  });

  testWidgets('tips not found in the store look the same as no store', (
    tester,
  ) async {
    await pumpThanks(
      tester,
      gateway: FakePurchaseGateway(
        result: const ProductsResult(notFound: TipIds.all),
      ),
    );

    expect(find.text(Strings.tipsUnavailable), findsOneWidget);
    expect(find.byType(WrapButton), findsNothing);
  });

  testWidgets('the app default has no store and says so', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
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
        .pushNamed(AppRoutes.thanks);
    await tester.pumpAndSettle();

    expect(find.text(Strings.tipsUnavailable), findsOneWidget);
  });

  testWidgets('the Thanks text keeps saying every feature is free', (
    tester,
  ) async {
    await pumpThanks(tester);

    expect(find.text(Strings.thanksText2), findsOneWidget);
    expect(Strings.thanksText2, contains('No feature is ever locked'));
  });

  testWidgets('tip scenes stay greyed in Scenery until picked', (tester) async {
    final h = await pumpThanks(
      tester,
      settings: const AppSettings(ownedTips: [TipIds.small]),
    );
    expect(h.support.credits, 1);
    // Tall enough for every plate: the rows are built on demand.
    tester.view.physicalSize = const Size(800, 4000);
    addTearDown(tester.view.reset);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.scenery);
    await tester.pumpAndSettle();

    // A paid tip alone is not an unlock: the scene is chosen first.
    expect(
      find.text(Strings.sceneryLockedHint),
      findsNWidgets(tipScenes.length),
    );
  });

  testWidgets('with no tip scene left the tier buttons are off', (
    tester,
  ) async {
    final h = await pumpThanks(
      tester,
      settings: AppSettings(unlockedScenes: [for (final s in tipScenes) s.id]),
    );

    expect(find.text(Strings.tipsAllScenes), findsOneWidget);
    final button = tester.widget<WrapButton>(
      find.ancestor(
        of: find.text(Strings.tipButton(Strings.tipSmall, 'kr 15,00')),
        matching: find.byType(WrapButton),
      ),
    );
    expect(button.onPressed, isNull);
    expect(h.gateway.bought, isEmpty);
  });

  testWidgets('with three tips and three tip scenes, no credit is kept', (
    tester,
  ) async {
    await pumpThanks(
      tester,
      settings: AppSettings(
        ownedTips: TipIds.all,
        unlockedScenes: [for (final s in tipScenes) s.id],
      ),
    );

    // Each tip covers one scene, so nothing is left over to keep.
    expect(find.text(Strings.tipsAllScenes), findsOneWidget);
    expect(find.text(Strings.tipsCreditKept), findsNothing);
    expect(find.text(Strings.tipChooseScene), findsNothing);
  });

  testWidgets('one credit and two locked tip scenes offer the picker', (
    tester,
  ) async {
    await pumpThanks(
      tester,
      settings: const AppSettings(ownedTips: [TipIds.small]),
    );

    expect(find.text(Strings.tipChooseScene), findsOneWidget);
  });

  testWidgets('a restore that fails shows the failure line', (tester) async {
    final h = await pumpThanks(tester);
    h.gateway.restoreOk = false;

    await tester.tap(find.text(Strings.tipRestore));
    await tester.pumpAndSettle();

    expect(find.text(Strings.tipNoticeFailed), findsOneWidget);
  });

  testWidgets('the picker rows are kit cards with a label', (tester) async {
    await pumpThanks(tester);
    await tester.tap(tipButton(Strings.tipMedium, 'kr 35,00'));
    await tester.pumpAndSettle();

    final card = tester.widget<PencilCard>(find.byKey(ValueKey(tipScene.id)));
    expect(card.onTap, isNotNull);
    expect(card.semanticLabel, contains(tipScene.title));
    expect(card.semanticLabel, contains(tipScene.styleNote));
  });

  testWidgets('tips and the picker hold text scale 2.0 without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = FakePurchaseGateway();
    final collection = fakeCollection();
    final support = SupportStore(
      gateway: fake,
      collection: collection,
      saveNow: () async {},
    );
    addTearDown(support.dispose);
    addTearDown(fake.close);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: collection,
          support: support,
        ),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.thanks);
    await tester.pumpAndSettle();

    // The price stays in the label: the button wraps, it does not cut.
    await tester.scrollUntilVisible(
      tipButton(Strings.tipBig, 'kr 70,00'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tipButton(Strings.tipBig, 'kr 70,00'), findsOneWidget);
    await tester.ensureVisible(tipButton(Strings.tipBig, 'kr 70,00'));
    await tester.pumpAndSettle();
    await tester.tap(tipButton(Strings.tipBig, 'kr 70,00'));
    await tester.pumpAndSettle();
    expect(find.byType(ScenePicker), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
