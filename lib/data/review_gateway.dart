import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:in_app_review/in_app_review.dart';

/// The one door to the store's own rating prompt. The app calls it at most
/// once per install, and nothing in the app depends on what comes back: the
/// store decides whether to show anything, and never says whether the user
/// rated.
abstract class ReviewGateway {
  /// Asks the store to show its rating prompt, if it wants to. Never throws.
  Future<void> requestReview();
}

/// The gateway of a phone with no store (tests, desktop): does nothing.
class NoReviewGateway implements ReviewGateway {
  const NoReviewGateway();

  @override
  Future<void> requestReview() async {}
}

/// The real prompt, through the `in_app_review` plugin (Play In-App Review on
/// Android, StoreKit on iPhone). It touches the plugin only when asked.
class StoreReviewGateway implements ReviewGateway {
  const StoreReviewGateway();

  /// The real prompt on a phone that has a store, otherwise a gateway that
  /// does nothing.
  static ReviewGateway forThisPhone() {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return const NoReviewGateway();
    }
    return const StoreReviewGateway();
  }

  @override
  Future<void> requestReview() async {
    try {
      final review = InAppReview.instance;
      if (await review.isAvailable()) await review.requestReview();
    } catch (_) {
      // The prompt is a nicety: a failure is not worth a message.
    }
  }
}
