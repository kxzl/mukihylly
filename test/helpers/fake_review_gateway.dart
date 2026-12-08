import 'package:mukihylly/data/review_gateway.dart';

/// Counts rating requests. It never opens a store.
class FakeReviewGateway implements ReviewGateway {
  int requests = 0;

  @override
  Future<void> requestReview() async => requests++;
}
