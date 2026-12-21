import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/treat_store.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';

import '../helpers/fake_catalog.dart';
import '../helpers/fake_review_gateway.dart';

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
