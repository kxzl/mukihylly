/// Days of use that unlock the treat scene.
const int treatDays = 14;

/// Owned mugs that unlock the treat scene. Wishlist mugs do not count.
const int treatMugs = 10;

/// How far the user is from the everyone's-treat scene. It depends on the day
/// and the collection only, never on anything the user did in a store.
class TreatProgress {
  const TreatProgress({required this.ownedMugs, required this.daysUsed});

  /// Owned mugs (not copies, not wishlist).
  final int ownedMugs;

  /// Whole days since the first run.
  final int daysUsed;

  /// True when 14 days have passed or 10 mugs are owned.
  bool get unlocked => daysUsed >= treatDays || ownedMugs >= treatMugs;

  /// Days left until the day rule unlocks the scene, never below zero.
  int get daysLeft => daysUsed >= treatDays ? 0 : treatDays - daysUsed;
}

/// The progress on [now], with the first run on [firstRun] (null counts as
/// today) and [ownedCount] owned mugs. Days are calendar days, so the time of
/// day and daylight saving do not matter.
TreatProgress treatProgress({
  required DateTime? firstRun,
  required DateTime now,
  required int ownedCount,
}) {
  var days = 0;
  if (firstRun != null) {
    final from = DateTime.utc(firstRun.year, firstRun.month, firstRun.day);
    final to = DateTime.utc(now.year, now.month, now.day);
    days = to.difference(from).inDays;
    if (days < 0) days = 0;
  }
  return TreatProgress(ownedMugs: ownedCount, daysUsed: days);
}
