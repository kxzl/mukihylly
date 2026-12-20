/// When the user got a mug, as the user knows it. Most people owned their mugs
/// long before they installed the app, so this is not the day the mark was
/// set (that stays in `CollectionEntry.added`).
///
/// Four kinds:
/// - [OwnedSinceKind.app]: the user never edited it. The day the mug was added
///   in the app is shown. Nothing is written for it, so every file from before
///   this field reads as this kind and no date is lost.
/// - [OwnedSinceKind.exact]: a day the user picked.
/// - [OwnedSinceKind.year]: only a year.
/// - [OwnedSinceKind.unknown]: the user does not know.
class OwnedSince {
  /// The user never edited it: the day added in the app is shown.
  const OwnedSince.app() : kind = OwnedSinceKind.app, date = null, year = null;

  /// A day the user picked (the time of day is dropped).
  OwnedSince.exact(DateTime day)
    : kind = OwnedSinceKind.exact,
      date = DateTime(day.year, day.month, day.day),
      year = null;

  /// Only a year.
  const OwnedSince.inYear(int this.year)
    : kind = OwnedSinceKind.year,
      date = null;

  /// The user does not know.
  const OwnedSince.unknown()
    : kind = OwnedSinceKind.unknown,
      date = null,
      year = null;

  /// The first year the app lets the user pick: the first Arabia Moomin mugs
  /// came out in 1990.
  static const int firstYear = 1990;

  /// Reads the stored text: `yyyy-mm-dd`, `yyyy` or `unknown`. Anything else
  /// (missing, a bad or a future format) reads as [OwnedSince.app], so the
  /// shown date is never lost.
  static OwnedSince fromJson(Object? json) {
    if (json is! String) return const OwnedSince.app();
    if (json == 'unknown') return const OwnedSince.unknown();
    final y = RegExp(r'^(\d{4})$').firstMatch(json);
    if (y != null) return OwnedSince.inYear(int.parse(y[1]!));
    final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(json);
    if (d != null) {
      final year = int.parse(d[1]!);
      final month = int.parse(d[2]!);
      final day = int.parse(d[3]!);
      final date = DateTime(year, month, day);
      if (date.year == year && date.month == month && date.day == day) {
        return OwnedSince.exact(date);
      }
    }
    return const OwnedSince.app();
  }

  final OwnedSinceKind kind;

  /// The day, for [OwnedSinceKind.exact].
  final DateTime? date;

  /// The year, for [OwnedSinceKind.year].
  final int? year;

  /// The text written to the file, or null for [OwnedSinceKind.app] (nothing
  /// is written).
  String? toJson() => switch (kind) {
    OwnedSinceKind.app => null,
    OwnedSinceKind.unknown => 'unknown',
    OwnedSinceKind.year => year.toString().padLeft(4, '0'),
    OwnedSinceKind.exact =>
      '${date!.year.toString().padLeft(4, '0')}-'
          '${date!.month.toString().padLeft(2, '0')}-'
          '${date!.day.toString().padLeft(2, '0')}',
  };

  /// The day to order by, or null when there is none ([OwnedSinceKind.unknown]
  /// sorts last). [added] is the day added in the app, used for
  /// [OwnedSinceKind.app]. A year counts as the first of January.
  DateTime? sortDate(DateTime added) => switch (kind) {
    OwnedSinceKind.app => added,
    OwnedSinceKind.exact => date,
    OwnedSinceKind.year => DateTime(year!),
    OwnedSinceKind.unknown => null,
  };

  @override
  bool operator ==(Object other) =>
      other is OwnedSince &&
      other.kind == kind &&
      other.date == date &&
      other.year == year;

  @override
  int get hashCode => Object.hash(kind, date, year);

  @override
  String toString() => 'OwnedSince(${toJson() ?? 'app'})';
}

enum OwnedSinceKind { app, exact, year, unknown }
