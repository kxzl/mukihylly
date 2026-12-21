import '../models/collection_entry.dart';
import '../models/owned_since.dart';

/// The owned counts that get a rubber stamp on the "Owned" slip.
const List<int> stampMilestones = [
  25,
  50,
  75,
  100,
  150,
  200,
  250,
  300,
  400,
  500,
];

/// The milestone to stamp, or null. [owned] is the number of owned mugs right
/// after the user marked one, [stamped] the highest milestone stamped before
/// (`AppSettings.stampedMilestone`). Only an exact milestone that is higher
/// than the last stamped one is due, so un-marking and marking the same mug
/// again never stamps twice.
int? stampDue(int owned, int stamped) =>
    stampMilestones.contains(owned) && owned > stamped ? owned : null;

/// A mug (or several) that came to the shelf on this day in an earlier year.
class Anniversary {
  const Anniversary({
    required this.mugId,
    required this.years,
    required this.mugs,
  });

  /// The mug the slip names: the first by id of those that came that day.
  final String mugId;

  /// Whole years ago, 1 or more.
  final int years;

  /// How many mugs came that day (1 or more).
  final int mugs;
}

/// The day a mug "came to the shelf" for the anniversary slip, or null when
/// there is none. An owned-since day the user picked counts; so does the day
/// added when the user never edited it. A year only and "I do not know" never
/// do (there is no day to match).
DateTime? anniversaryDay(CollectionEntry entry) {
  if (entry.mark != Mark.owned) return null;
  return switch (entry.since.kind) {
    OwnedSinceKind.app => entry.added,
    OwnedSinceKind.exact => entry.since.date,
    OwnedSinceKind.year || OwnedSinceKind.unknown => null,
  };
}

/// True when [day] falls on [today]'s day and month in an earlier year. A
/// mug from 29 February is remembered on 28 February in a year with no 29th.
bool isAnniversaryOf(DateTime day, DateTime today) {
  if (day.year >= today.year) return false;
  if (day.month == today.month && day.day == today.day) return true;
  return day.month == 2 &&
      day.day == 29 &&
      today.month == 2 &&
      today.day == 28 &&
      !_isLeap(today.year);
}

bool _isLeap(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

/// The anniversary to show on [today], or null. Of the mugs that came on this
/// day, the oldest group wins (the most years); [entries] are the user's
/// entries by mug id, [known] says whether a mug id is in the catalog (a
/// slip never names a mug it cannot show).
Anniversary? findAnniversary({
  required DateTime today,
  required Map<String, CollectionEntry> entries,
  required bool Function(String id) known,
}) {
  final byYears = <int, List<String>>{};
  for (final e in entries.entries) {
    final day = anniversaryDay(e.value);
    if (day == null || !isAnniversaryOf(day, today)) continue;
    if (!known(e.key)) continue;
    (byYears[today.year - day.year] ??= []).add(e.key);
  }
  if (byYears.isEmpty) return null;
  final years = byYears.keys.reduce((a, b) => a > b ? a : b);
  final ids = byYears[years]!..sort();
  return Anniversary(mugId: ids.first, years: years, mugs: ids.length);
}
