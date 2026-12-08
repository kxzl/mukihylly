import 'dart:math';

import '../models/app_settings.dart';
import '../ui/screens/settings/scenes.dart';

/// The product ids of the three tips. They are created in Play Console as
/// one-time (non-consumable) products with these exact ids.
abstract final class TipIds {
  static const String small = 'tip_small';
  static const String medium = 'tip_medium';
  static const String large = 'tip_large';

  /// The three tips, smallest first.
  static const List<String> all = [small, medium, large];
}

/// How many scenes the user may still pick: one for each confirmed tip, minus
/// the tip scenes already picked. Tips are one-time products, so there are at
/// most three. The store, not the app, says which tips were paid for.
int tipCredits(AppSettings settings) {
  final paid = settings.ownedTips.where(TipIds.all.contains).toSet().length;
  final used = tipScenes
      .where((scene) => settings.unlockedScenes.contains(scene.id))
      .length;
  return max(0, paid - used);
}

/// The tip scenes the user has not unlocked yet, in list order.
List<SceneInfo> lockedTipScenes(AppSettings settings) => [
  for (final scene in tipScenes)
    if (!settings.unlockedScenes.contains(scene.id)) scene,
];
