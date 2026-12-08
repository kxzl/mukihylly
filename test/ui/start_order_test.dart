import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/support_store.dart';
import 'package:mukihylly/data/treat_store.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_purchase_gateway.dart';
import '../helpers/fake_review_gateway.dart';

/// Records whether the home screen was already in the tree when [start] ran.
class _WatchedSupport extends SupportStore {
  _WatchedSupport({
    required super.gateway,
    required super.collection,
    required this.homeIsBuilt,
  }) : super(saveNow: () async {});

  final bool Function() homeIsBuilt;
  final List<bool> startedAfterHome = [];

  @override
  void start() {
    startedAfterHome.add(homeIsBuilt());
    super.start();
  }
}

/// Records whether the home screen was already in the tree when [start] ran.
class _WatchedTreat extends TreatStore {
  _WatchedTreat({
    required super.collection,
    required super.reviews,
    required this.homeIsBuilt,
  });

  final bool Function() homeIsBuilt;
  final List<bool> startedAfterHome = [];

  @override
  Future<void> start() {
    startedAfterHome.add(homeIsBuilt());
    return super.start();
  }
}

void main() {
  testWidgets('the store is not touched until the first frame has been built', (
    tester,
  ) async {
    final gateway = FakePurchaseGateway();
    final collection = fakeCollection();
    final support = _WatchedSupport(
      gateway: gateway,
      collection: collection,
      homeIsBuilt: () => tester.any(find.byType(HomeScreen)),
    );
    addTearDown(support.dispose);
    addTearDown(gateway.close);

    // Building the app objects does not reach the store.
    expect(gateway.isListening, isFalse);
    expect(gateway.refreshCalls, 0);

    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: collection,
        support: support,
      ),
    );

    // start() ran once, and only when the home screen was already built.
    expect(support.startedAfterHome, [true]);
    expect(gateway.isListening, isTrue);
    expect(gateway.refreshCalls, 1);
    expect(gateway.loadCalls, 0);
  });

  testWidgets('the treat and the rating request wait for the first frame', (
    tester,
  ) async {
    final collection = fakeCollection();
    final reviews = FakeReviewGateway();
    final treat = _WatchedTreat(
      collection: collection,
      reviews: reviews,
      homeIsBuilt: () => tester.any(find.byType(HomeScreen)),
    );
    addTearDown(treat.dispose);

    // Built, but nothing has been recorded or asked.
    expect(collection.value.settings.firstRun, isNull);
    expect(treat.startedAfterHome, isEmpty);

    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: collection,
        treat: treat,
      ),
    );

    expect(treat.startedAfterHome, [true]);
    expect(collection.value.settings.firstRun, isNotNull);
    expect(reviews.requests, 0);
  });
}
