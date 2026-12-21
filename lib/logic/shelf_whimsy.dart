/// What the shelf wears for the time of year: nothing in summer.
enum ShelfSeason {
  /// Snow on the steps: December to February.
  snow,

  /// Anemones and moss: April and May.
  anemones,

  /// Fallen leaves: September to November.
  leaves;

  /// The clock. A test sets it.
  static DateTime Function() now = DateTime.now;

  /// The dressing for [date] by the phone's calendar (the northern year), or
  /// null in March and from June to August.
  static ShelfSeason? of(DateTime date) => switch (date.month) {
    12 || 1 || 2 => snow,
    4 || 5 => anemones,
    9 || 10 || 11 => leaves,
    _ => null,
  };
}

/// The leaves of the shelf's plant for [owned] mugs: a sprout (0) until ten,
/// then one more leaf for every ten, and a flower (10) at a hundred.
int plantLeavesFor(int owned) => (owned ~/ 10).clamp(0, 10);

/// The most days after it was added that a mug still gets the squirrel.
const int squirrelMaxAgeDays = 1;

/// Whether the squirrel comes to greet a mug added on [added] (a day, as the
/// collection keeps it), seen on [today]. [lastVisit] is the day of the last
/// visit, or null for none. Only a mug of today or yesterday, and only one
/// added after the last visit, so a visit comes at most once a day and an
/// old collection (a restore, an update of the app) gets none.
bool squirrelDue({
  required DateTime added,
  required DateTime? lastVisit,
  required DateTime today,
}) {
  final day = DateTime(today.year, today.month, today.day);
  final addedDay = DateTime(added.year, added.month, added.day);
  if (addedDay.isAfter(day)) return false;
  if (day.difference(addedDay).inDays > squirrelMaxAgeDays) return false;
  if (lastVisit == null) return true;
  final visitDay = DateTime(lastVisit.year, lastVisit.month, lastVisit.day);
  return addedDay.isAfter(visitDay);
}
