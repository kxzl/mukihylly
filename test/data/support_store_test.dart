import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/purchase_gateway.dart';
import 'package:mukihylly/data/support_store.dart';
import 'package:mukihylly/logic/tip_credits.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/ui/screens/settings/scenes.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_purchase_gateway.dart';

/// Lets the stream and the microtasks of the fake store run.
Future<void> settle() => Future<void>.delayed(Duration.zero);

SupportStore started(FakePurchaseGateway gateway, {AppSettings? settings}) {
  final collection = fakeCollection(settings: settings ?? const AppSettings());
  final store = SupportStore(
    gateway: gateway,
    collection: collection,
    saveNow: () async => gateway.log.add('save'),
  )..start();
  addTearDown(store.dispose);
  addTearDown(gateway.close);
  return store;
}

AppSettings settingsOf(SupportStore store) => store.collection.value.settings;

void main() {
  final tipScene = tipScenes.first;

  group('loading', () {
    test('prices and products come from the store', () async {
      final store = started(FakePurchaseGateway());
      await store.load();

      expect(store.status, SupportStatus.ready);
      expect(store.products.map((p) => p.id), TipIds.all);
      expect(store.products.map((p) => p.price), [
        'kr 15,00',
        'kr 35,00',
        'kr 70,00',
      ]);
    });

    test(
      'a store that is not there is unavailable, with no products',
      () async {
        final store = started(
          FakePurchaseGateway(result: ProductsResult.unavailable),
        );
        await store.load();

        expect(store.status, SupportStatus.unavailable);
        expect(store.products, isEmpty);
      },
    );

    test('products the store does not know are unavailable', () async {
      final store = started(
        FakePurchaseGateway(result: const ProductsResult(notFound: TipIds.all)),
      );
      await store.load();

      expect(store.status, SupportStatus.unavailable);
    });

    test('a missing tier is left out, the others stay', () async {
      final store = started(
        FakePurchaseGateway(
          result: ProductsResult(
            products: [fakeTips[2], fakeTips[0]],
            notFound: const [TipIds.medium],
          ),
        ),
      );
      await store.load();

      expect(store.status, SupportStatus.ready);
      expect(store.products.map((p) => p.id), [TipIds.small, TipIds.large]);
    });

    test('an unavailable store is asked again on the next open', () async {
      final gateway = FakePurchaseGateway(result: ProductsResult.unavailable);
      final store = started(gateway);
      await store.open();
      gateway.result = const ProductsResult(products: fakeTips);
      await store.open();

      expect(gateway.loadCalls, 2);
      expect(store.status, SupportStatus.ready);
    });

    test('products are asked for once while they are known', () async {
      final gateway = FakePurchaseGateway();
      final store = started(gateway);
      await store.open();
      await store.open();

      expect(gateway.loadCalls, 1);
    });
  });

  group('buying', () {
    for (final product in fakeTips) {
      test(
        '${product.id} records the tip, completes it and gives a credit',
        () async {
          final gateway = FakePurchaseGateway();
          final store = started(gateway);
          await store.load();
          final events = <SupportEvent>[];
          store.events.listen(events.add);

          await store.buy(product);
          await settle();

          expect(settingsOf(store).ownedTips, [product.id]);
          expect(gateway.completed.single.productId, product.id);
          expect(store.credits, 1);
          expect(events, [SupportEvent.purchased]);
          expect(store.notice, SupportNotice.none);
        },
      );
    }

    test('without a purchase there is no tip and no credit', () async {
      final store = started(FakePurchaseGateway());
      await store.load();

      expect(settingsOf(store).ownedTips, isEmpty);
      expect(store.credits, 0);
      expect(store.chooseScene(tipScene.id), isFalse);
      expect(settingsOf(store).unlockedScenes, isEmpty);
    });

    test(
      'a purchase the store does not need completed is not completed',
      () async {
        final gateway = FakePurchaseGateway(needsCompletion: false);
        final store = started(gateway);
        await store.buy(fakeTips.first);
        await settle();

        expect(settingsOf(store).ownedTips, [TipIds.small]);
        expect(gateway.completed, isEmpty);
      },
    );

    test('a cancelled purchase changes nothing and says so', () async {
      final gateway = FakePurchaseGateway(
        buyOutcome: PurchaseOutcome.cancelled,
      );
      final store = started(gateway);
      await store.buy(fakeTips.first);
      await settle();

      expect(settingsOf(store).ownedTips, isEmpty);
      expect(store.credits, 0);
      expect(store.notice, SupportNotice.cancelled);
    });

    test('a failed purchase changes nothing and says so', () async {
      final gateway = FakePurchaseGateway(buyOutcome: PurchaseOutcome.failed);
      final store = started(gateway);
      await store.buy(fakeTips.first);
      await settle();

      expect(settingsOf(store).ownedTips, isEmpty);
      expect(store.notice, SupportNotice.failed);
    });

    test('a store dialog that cannot open says the tip failed', () async {
      final gateway = FakePurchaseGateway()..buyStarts = false;
      final store = started(gateway);
      await store.buy(fakeTips.first);

      expect(settingsOf(store).ownedTips, isEmpty);
      expect(store.notice, SupportNotice.failed);
    });

    test(
      'a pending purchase delivers nothing until the store confirms',
      () async {
        final gateway = FakePurchaseGateway(
          buyOutcome: PurchaseOutcome.pending,
        );
        final store = started(gateway);
        await store.buy(fakeTips.first);
        await settle();

        expect(settingsOf(store).ownedTips, isEmpty);
        expect(store.isPending(TipIds.small), isTrue);
        expect(store.notice, SupportNotice.pending);

        // Later, possibly on another start of the app, the store confirms.
        gateway.emit(
          const PurchaseUpdate(
            productId: TipIds.small,
            outcome: PurchaseOutcome.purchased,
            needsCompletion: true,
          ),
        );
        await settle();

        expect(settingsOf(store).ownedTips, [TipIds.small]);
        expect(store.isPending(TipIds.small), isFalse);
        expect(store.notice, SupportNotice.none);
        expect(gateway.completed, hasLength(1));
      },
    );

    test('the same purchase twice is one tip', () async {
      final gateway = FakePurchaseGateway();
      final store = started(gateway);
      for (var i = 0; i < 2; i++) {
        gateway.emit(
          const PurchaseUpdate(
            productId: TipIds.large,
            outcome: PurchaseOutcome.purchased,
            needsCompletion: true,
          ),
        );
        await settle();
      }

      expect(settingsOf(store).ownedTips, [TipIds.large]);
      expect(store.credits, 1);
    });

    test('a purchase of an unknown product is ignored', () async {
      final gateway = FakePurchaseGateway();
      final store = started(gateway);
      gateway.emit(
        const PurchaseUpdate(
          productId: 'something_else',
          outcome: PurchaseOutcome.purchased,
        ),
      );
      await settle();

      expect(settingsOf(store).ownedTips, isEmpty);
    });
  });

  group('what the real store sends', () {
    test(
      'a cancelled purchase with an empty product id still says so',
      () async {
        final gateway = FakePurchaseGateway(
          buyOutcome: PurchaseOutcome.cancelled,
          emptyIdOnError: true,
        );
        final store = started(gateway);
        await store.buy(fakeTips.first);
        await settle();

        expect(store.notice, SupportNotice.cancelled);
        expect(settingsOf(store).ownedTips, isEmpty);
      },
    );

    test(
      'a failed purchase with an empty id says so and restores once',
      () async {
        final gateway = FakePurchaseGateway(
          buyOutcome: PurchaseOutcome.failed,
          emptyIdOnError: true,
          restoreProductIds: [TipIds.small],
        );
        final store = started(gateway);
        await store.buy(fakeTips.first);
        await settle();

        // "Already owned": the restore brings the tip back and clears the line.
        expect(gateway.restoreCalls, 1);
        expect(settingsOf(store).ownedTips, [TipIds.small]);
        expect(store.notice, SupportNotice.none);
      },
    );

    test('a failed purchase with nothing to restore keeps the line', () async {
      final gateway = FakePurchaseGateway(
        buyOutcome: PurchaseOutcome.failed,
        emptyIdOnError: true,
      );
      final store = started(gateway);
      await store.buy(fakeTips.first);
      await settle();

      expect(store.notice, SupportNotice.failed);
      expect(gateway.restoreCalls, 1);
    });

    test('an empty-id cancel frees a button that was waiting', () async {
      final gateway = FakePurchaseGateway(buyOutcome: PurchaseOutcome.pending);
      final store = started(gateway);
      await store.buy(fakeTips.first);
      await settle();
      expect(store.isPending(TipIds.small), isTrue);

      gateway.emit(
        const PurchaseUpdate(productId: '', outcome: PurchaseOutcome.cancelled),
      );
      await settle();

      expect(store.isPending(TipIds.small), isFalse);
      expect(store.notice, SupportNotice.cancelled);
    });

    test(
      'a purchase of a product we do not sell is not acknowledged',
      () async {
        final gateway = FakePurchaseGateway();
        final store = started(gateway);
        gateway.emit(
          const PurchaseUpdate(
            productId: 'renamed_tip',
            outcome: PurchaseOutcome.purchased,
            needsCompletion: true,
          ),
        );
        await settle();

        expect(settingsOf(store).ownedTips, isEmpty);
        expect(gateway.completed, isEmpty);
      },
    );

    test('the tip is saved before the store is told', () async {
      final gateway = FakePurchaseGateway();
      final store = started(gateway);
      await store.buy(fakeTips.first);
      await settle();

      expect(gateway.log, ['save', 'complete']);
    });
  });

  group('at the start of the app', () {
    test(
      'the store is asked quietly for purchases not delivered yet',
      () async {
        final gateway = FakePurchaseGateway(refreshProductIds: [TipIds.medium]);
        final collection = fakeCollection();
        final store = SupportStore(
          gateway: gateway,
          collection: collection,
          saveNow: () async {},
        );
        addTearDown(store.dispose);
        addTearDown(gateway.close);
        expect(gateway.refreshCalls, 0);

        store.start();
        await settle();
        store.start();

        expect(gateway.refreshCalls, 1);
        expect(gateway.loadCalls, 0);
        // A payment that cleared while the app was closed is delivered and
        // acknowledged without the Thanks screen being opened.
        expect(settingsOf(store).ownedTips, [TipIds.medium]);
        expect(gateway.completed.single.productId, TipIds.medium);
      },
    );
  });

  group('restoring', () {
    test('a restored purchase unlocks a tip on a fresh store', () async {
      final gateway = FakePurchaseGateway(
        restoreProductIds: [TipIds.small, TipIds.large],
      );
      final store = started(gateway);
      final events = <SupportEvent>[];
      store.events.listen(events.add);
      await store.open();
      await settle();

      expect(gateway.restoreCalls, 1);
      expect(settingsOf(store).ownedTips, [TipIds.small, TipIds.large]);
      expect(store.credits, 2);
      expect(gateway.completed, hasLength(2));
      // A restore is not a new purchase: no picker pops up by itself.
      expect(events, isEmpty);
    });

    test('opening again does not restore again, the button does', () async {
      final gateway = FakePurchaseGateway();
      final store = started(gateway);
      await store.open();
      await store.open();
      expect(gateway.restoreCalls, 1);

      await store.restore();
      expect(gateway.restoreCalls, 2);
    });

    test('a restore with nothing to restore changes nothing', () async {
      final store = started(FakePurchaseGateway());
      await store.open();
      await settle();

      expect(settingsOf(store).ownedTips, isEmpty);
    });

    test('a restore that fails says so', () async {
      final gateway = FakePurchaseGateway()..restoreOk = false;
      final store = started(gateway);
      await store.restore();

      expect(store.notice, SupportNotice.failed);
    });

    test(
      'a restore that failed at open is tried again at the next open',
      () async {
        final gateway = FakePurchaseGateway()..restoreOk = false;
        final store = started(gateway);
        await store.open();
        gateway.restoreOk = true;
        await store.open();

        expect(gateway.restoreCalls, 2);
      },
    );

    test('no restore is tried when the store is not there', () async {
      final gateway = FakePurchaseGateway(result: ProductsResult.unavailable);
      final store = started(gateway);
      await store.open();

      expect(gateway.restoreCalls, 0);
    });
  });

  group('choosing a scene', () {
    test('one tip unlocks the chosen tip scene and uses the credit', () async {
      final store = started(
        FakePurchaseGateway(),
        settings: const AppSettings(ownedTips: [TipIds.medium]),
      );
      expect(store.credits, 1);

      expect(store.chooseScene(tipScene.id), isTrue);

      expect(settingsOf(store).unlockedScenes, [tipScene.id]);
      expect(store.credits, 0);
      expect(tipScene.isAvailable(settingsOf(store).unlockedScenes), isTrue);
    });

    test('a scene that is not a locked tip scene cannot be chosen', () async {
      final store = started(
        FakePurchaseGateway(),
        settings: const AppSettings(ownedTips: [TipIds.medium]),
      );

      expect(store.chooseScene(scenes.first.id), isFalse);
      expect(store.chooseScene('no-such-scene'), isFalse);
      expect(settingsOf(store).unlockedScenes, isEmpty);
    });

    test('a scene is chosen once', () async {
      final store = started(
        FakePurchaseGateway(),
        settings: const AppSettings(ownedTips: [TipIds.small, TipIds.large]),
      );

      expect(store.chooseScene(tipScene.id), isTrue);
      expect(store.chooseScene(tipScene.id), isFalse);
      expect(settingsOf(store).unlockedScenes, [tipScene.id]);
    });
  });

  group('when no tip scene is left', () {
    test('tipping is off, and a kept credit is not lost', () {
      final all = [for (final scene in tipScenes) scene.id];
      final fresh = started(FakePurchaseGateway());
      expect(fresh.canTip, isTrue);

      final done = started(
        FakePurchaseGateway(),
        settings: AppSettings(
          ownedTips: const [TipIds.small],
          unlockedScenes: all,
        ),
      );
      expect(done.canTip, isFalse);
      expect(done.credits, 0);

      // Two of the three tip scenes picked, all three tips paid: one credit
      // is kept, and no tip is offered while it covers the last scene.
      final kept = started(
        FakePurchaseGateway(),
        settings: AppSettings(
          ownedTips: TipIds.all,
          unlockedScenes: [tipScenes[0].id, tipScenes[1].id],
        ),
      );
      expect(kept.canTip, isFalse);
      expect(kept.credits, 1);
      expect(kept.chooseScene(tipScenes[0].id), isFalse);
      expect(kept.chooseScene(tipScenes[2].id), isTrue);
      expect(kept.credits, 0);
    });

    test('one scene left and one unused credit: no second tip is offered', () {
      final store = started(
        FakePurchaseGateway(),
        settings: AppSettings(
          ownedTips: TipIds.all,
          unlockedScenes: [tipScenes[0].id, tipScenes[1].id],
        ),
      );
      expect(store.credits, 1);
      expect(store.canTip, isFalse);
    });

    test('three tip scenes: each tip is offered until all are covered', () {
      for (final paid in [0, 1, 2]) {
        final store = started(
          FakePurchaseGateway(),
          settings: AppSettings(ownedTips: TipIds.all.take(paid).toList()),
        );
        expect(store.canTip, isTrue, reason: '$paid paid');
      }
      final store = started(
        FakePurchaseGateway(),
        settings: AppSettings(ownedTips: TipIds.all),
      );
      expect(store.canTip, isFalse);
      expect(store.credits, 3);
    });
  });

  group('credits', () {
    test('count paid tips minus the tip scenes picked', () {
      expect(tipCredits(const AppSettings()), 0);
      expect(tipCredits(const AppSettings(ownedTips: [TipIds.small])), 1);
      expect(
        tipCredits(
          AppSettings(ownedTips: TipIds.all, unlockedScenes: [tipScene.id]),
        ),
        2,
      );
      expect(tipCredits(const AppSettings(ownedTips: ['other', 'other'])), 0);
    });

    test('free scenes in the unlocked list use no credit', () {
      expect(
        tipCredits(
          AppSettings(
            ownedTips: const [TipIds.small],
            unlockedScenes: [scenes.first.id],
          ),
        ),
        1,
      );
    });
  });

  test('only tip code reads the tips flag', () {
    // A tip adds one scene and nothing else: no feature may look at it.
    const allowed = {
      'lib/models/app_settings.dart',
      'lib/logic/tip_credits.dart',
      'lib/data/support_store.dart',
      'lib/ui/screens/thanks_screen.dart',
    };
    final readers = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final text = file.readAsStringSync();
      if (text.contains('ownedTips') || text.contains('tipCredits')) {
        readers.add(file.path);
      }
    }
    expect(readers.toSet().difference(allowed), isEmpty);
  });

  test('the tip code is not started by the store at construction', () async {
    final gateway = FakePurchaseGateway();
    final collection = fakeCollection();
    final store = SupportStore(gateway: gateway, collection: collection);
    addTearDown(store.dispose);
    addTearDown(gateway.close);

    expect(gateway.isListening, isFalse);
    expect(gateway.loadCalls, 0);
    store.start();
    expect(gateway.isListening, isTrue);
    expect(gateway.loadCalls, 0);
  });

  test('the unavailable gateway does nothing and throws nothing', () async {
    const gateway = UnavailablePurchaseGateway();
    expect((await gateway.loadProducts({'a'})).storeAvailable, isFalse);
    expect(await gateway.buy(fakeTips.first), isFalse);
    await gateway.restore();
    await gateway.complete(
      const PurchaseUpdate(productId: 'a', outcome: PurchaseOutcome.restored),
    );
    expect(await gateway.updates.isEmpty, isTrue);
  });
}
