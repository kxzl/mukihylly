/// What the user has said about one mug.
enum Mark { owned, wishlist }

/// The user's data for one mug (`docs/SPEC.md`, section 6, "Collection").
/// Immutable; the store replaces an entry instead of changing it.
class CollectionEntry {
  const CollectionEntry({
    required this.mark,
    required this.added,
    this.value,
    this.currency = defaultCurrency,
    this.duplicates = 0,
    this.everOwned = false,
    this.note,
    this.extra = const {},
  });

  /// The most extra copies the app lets the user count.
  static const int maxDuplicates = 99;

  /// The most characters a note keeps.
  static const int maxNoteLength = 1000;

  /// The currency of a [value] saved before values carried their own currency.
  static const String defaultCurrency = 'EUR';

  /// Reads one entry, or returns null if the mark is missing or unknown. Bad
  /// optional fields read as missing. Unknown fields are kept in [extra], so a
  /// newer app version does not lose them.
  static CollectionEntry? tryFromJson(Object? json, {required DateTime today}) {
    if (json is! Map) return null;
    final mark = Mark.values.asNameMap()[json['mark']];
    if (mark == null) return null;
    final value = json['value'];
    final duplicates = json['duplicates'];
    final added = json['added'];
    final currency = json['currency'];
    final note = json['note'];
    return CollectionEntry(
      mark: mark,
      added: (added is String ? parseDate(added) : null) ?? today,
      value: value is num && value.isFinite && value >= 0 ? value : null,
      // An old file has no currency: its values were all EUR.
      currency: currency is String && currency.isNotEmpty
          ? currency
          : defaultCurrency,
      duplicates: duplicates is int ? duplicates.clamp(0, maxDuplicates) : 0,
      everOwned: json['everOwned'] == true,
      note: note is String ? clipNote(note) : null,
      extra: {
        for (final e in json.entries)
          if (e.key is String && !_known.contains(e.key))
            e.key as String: e.value,
      },
    );
  }

  static const Set<String> _known = {
    'mark',
    'value',
    'currency',
    'duplicates',
    'added',
    'everOwned',
    'note',
  };

  /// [text] cut to [maxNoteLength], or null if it is empty or only spaces.
  static String? clipNote(String text) {
    if (text.trim().isEmpty) return null;
    return text.length > maxNoteLength
        ? text.substring(0, maxNoteLength)
        : text;
  }

  /// Owned or on the wishlist. No entry at all means no mark.
  final Mark mark;

  /// The day the mark was set (the time of day is always midnight).
  final DateTime added;

  /// What the user thinks one copy is worth, in [currency]. Null means "use
  /// the catalog range". A wishlist mug keeps its value, unseen, for when it is
  /// owned again.
  final num? value;

  /// The ISO code of the currency [value] was typed in. Only meaningful while
  /// [value] is set; a value is never converted when it is stored.
  final String currency;

  /// Copies beyond the first. Only owned mugs have any.
  final int duplicates;

  /// True once the mug has been owned, so a trip through the wishlist and back
  /// keeps [added] (the first time it was owned).
  final bool everOwned;

  /// The user's free-text note on the mug, or null for none. Kept while the
  /// mug is on the wishlist, and when it moves between owned and wishlist.
  final String? note;

  /// Fields this app version does not know, written back unchanged.
  final Map<String, Object?> extra;

  /// The first copy plus [duplicates]. Zero for a wishlist mug.
  int get copies => mark == Mark.owned ? 1 + duplicates : 0;

  /// Same entry with some fields changed. A null [value] or [note] keeps the
  /// old one; use [withoutValue] or [withoutNote] to clear it.
  CollectionEntry copyWith({
    Mark? mark,
    DateTime? added,
    num? value,
    String? currency,
    int? duplicates,
    bool? everOwned,
    String? note,
  }) => CollectionEntry(
    mark: mark ?? this.mark,
    added: added ?? this.added,
    value: value ?? this.value,
    currency: currency ?? this.currency,
    duplicates: duplicates ?? this.duplicates,
    everOwned: everOwned ?? this.everOwned,
    note: note ?? this.note,
    extra: extra,
  );

  /// Same entry with no value (and so back to the default currency).
  CollectionEntry withoutValue() => CollectionEntry(
    mark: mark,
    added: added,
    duplicates: duplicates,
    everOwned: everOwned,
    note: note,
    extra: extra,
  );

  /// Same entry with no note.
  CollectionEntry withoutNote() => CollectionEntry(
    mark: mark,
    added: added,
    value: value,
    currency: currency,
    duplicates: duplicates,
    everOwned: everOwned,
    extra: extra,
  );

  Map<String, dynamic> toJson() => {
    ...extra,
    'mark': mark.name,
    'value': ?value,
    if (value != null) 'currency': currency,
    'duplicates': duplicates,
    'added': formatDate(added),
    if (everOwned) 'everOwned': true,
    'note': ?note,
  };

  /// `yyyy-mm-dd`.
  static String formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// Reads `yyyy-mm-dd` (a longer ISO text is cut to its date), else null.
  static DateTime? parseDate(String text) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
    if (match == null) return null;
    final y = int.parse(match[1]!);
    final m = int.parse(match[2]!);
    final d = int.parse(match[3]!);
    final date = DateTime(y, m, d);
    // DateTime rolls 2026-02-31 over to March: that is a bad date.
    return date.year == y && date.month == m && date.day == d ? date : null;
  }

  @override
  bool operator ==(Object other) =>
      other is CollectionEntry &&
      other.mark == mark &&
      other.added == added &&
      other.value == value &&
      other.currency == currency &&
      other.duplicates == duplicates &&
      other.everOwned == everOwned &&
      other.note == note &&
      _sameMap(other.extra, extra);

  @override
  int get hashCode =>
      Object.hash(mark, added, value, currency, duplicates, everOwned, note);

  static bool _sameMap(Map<String, Object?> a, Map<String, Object?> b) =>
      _deepEqual(a, b);

  /// JSON-style equality: maps and lists compare by content, so a nested
  /// unknown field that was read twice is still equal.
  static bool _deepEqual(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.entries.every(
            (e) => b.containsKey(e.key) && _deepEqual(e.value, b[e.key]),
          );
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEqual(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}
