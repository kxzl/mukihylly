import 'dart:async';

import '../logic/treat_rule.dart';
import '../ui/screens/settings/scenes.dart';
import 'collection_store.dart';
import 'review_gateway.dart';

/// The scenes everyone unlocks with use (14 days or 10 owned mugs) and the
/// one-time rating request. The two are kept apart on purpose: the unlock
/// never depends on a rating, and the request never depends on anything but
/// "the unlock message has been shown on an earlier start".
///
/// Nothing runs until [start], which the app calls after the first frame.
class TreatStore {
  TreatStore({
    required this.collection,
    this.reviews = const NoReviewGateway(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final CollectionStore collection;
  final ReviewGateway reviews;
  final DateTime Function() _now;

  bool _started = false;

  /// The titles of the treat scenes, for the unlock message.
  String get sceneTitles => treatScenes.map((s) => s.title).join(', ');

  /// The progress right now.
  TreatProgress get progress => treatProgress(
    firstRun: collection.value.settings.firstRun,
    now: _now(),
    ownedCount: collection.value.ownedCount,
  );

  /// True from the unlock until the message has been shown once.
  bool get messageDue {
    final s = collection.value.settings;
    return s.treatUnlocked && !s.treatMessageShown;
  }

  /// Records the first run, unlocks the scene if the rule is met, and asks
  /// for a rating if the unlock message was shown on an earlier start. Call
  /// it once, after the first frame.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    final before = collection.value.settings;
    // Decided from what was saved by earlier starts, before this start can
    // unlock anything: the request never comes in the session of the message.
    final askForReview = before.treatMessageShown && !before.reviewAsked;
    if (before.firstRun == null) {
      final now = _now();
      collection.updateSettings(
        (s) => s.copyWith(firstRun: DateTime(now.year, now.month, now.day)),
      );
    }
    _unlockIfDue();
    if (!collection.value.settings.treatUnlocked) {
      collection.addListener(_unlockIfDue);
    }
    if (askForReview) {
      // Saved first, so a crash in the store prompt cannot make it come twice.
      collection.updateSettings((s) => s.copyWith(reviewAsked: true));
      unawaited(collection.flush());
      await reviews.requestReview();
    }
  }

  /// Marks the unlock message as shown, so it is never shown again.
  void markMessageShown() {
    collection.updateSettings((s) => s.copyWith(treatMessageShown: true));
  }

  void _unlockIfDue() {
    final s = collection.value.settings;
    if (s.treatUnlocked) {
      collection.removeListener(_unlockIfDue);
      return;
    }
    if (!progress.unlocked) return;
    collection.removeListener(_unlockIfDue);
    collection.updateSettings(
      (s) => s.copyWith(
        treatUnlocked: true,
        unlockedScenes: [
          ...s.unlockedScenes,
          for (final scene in treatScenes)
            if (!s.unlockedScenes.contains(scene.id)) scene.id,
        ],
      ),
    );
  }

  /// Stops watching the collection.
  void dispose() => collection.removeListener(_unlockIfDue);
}
