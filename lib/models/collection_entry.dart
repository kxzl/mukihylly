import 'owned_since.dart';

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
    this.since = const OwnedSince.app(),
    this.note,
    this.photo,
    this.photoAt,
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
    final photo = json['photo'];
    final photoAt = json['photoAt'];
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
      since: OwnedSince.fromJson(json['ownedSince']),
      note: note is String ? clipNote(note) : null,
      // A photo needs a safe relative path; anything else reads as no photo.
      photo: photo is String && isPhotoPath(photo) ? photo : null,
      photoAt: photo is String && isPhotoPath(photo) && photoAt is int
          ? photoAt
          : null,
      extra: {
        for (final e in json.entries)
          if (e.key is String && !_known.contains(e.key))
            e.key as String: e.value,
        // A photo path this app does not know (a newer file format) is not
        // used as a file, but it is kept and written back, so a later version
        // finds the photo link again.
        if (photo is String && !isPhotoPath(photo)) ...{
          'photo': photo,
          'photoAt': ?(photoAt is int ? photoAt : null),
        },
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
    'ownedSince',
    'note',
    'photo',
    'photoAt',
  };

  /// True for the relative path of a photo file inside the documents folder:
  /// `photos/<name>.png` or `.webp`, with no `..`, no backslash and no leading
  /// slash. The backup reads the same folder.
  static bool isPhotoPath(String path) =>
      RegExp(r'^photos/[A-Za-z0-9._-]+\.(png|webp)$').hasMatch(path) &&
      !path.contains('..');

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

  /// When the user got the mug, as they know it (see [OwnedSince]). Not the
  /// same as [added], which stays the day the mark was set in the app.
  final OwnedSince since;

  /// The user's free-text note on the mug, or null for none. Kept while the
  /// mug is on the wishlist, and when it moves between owned and wishlist.
  final String? note;

  /// Where the user's own photo of the mug is, relative to the app documents
  /// folder (`photos/<mug id>.webp`, or `.png` for a photo saved before 2026-12 or
  /// where the phone cannot encode WebP), or null for none. The picture is a file,
  /// not part of this document; the backup copies the `photos/` folder.
  final String? photo;

  /// When the photo was saved, in milliseconds since the epoch. It tells the
  /// image cache that the file at the same path changed. Null if no photo.
  final int? photoAt;

  /// Fields this app version does not know, written back unchanged.
  final Map<String, Object?> extra;

  /// True when the own photo is a baked paper cut-out (the style C look), drawn
  /// bare with no print card. Read from the `photoCutout` field, which the
  /// camera flow writes when it bakes the cut-out; it is missing on every photo
  /// saved before, and on a print-card photo, which keep the print card.
  bool get photoCutout => photo != null && extra[photoCutoutKey] == true;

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
    OwnedSince? since,
    String? note,
  }) => CollectionEntry(
    mark: mark ?? this.mark,
    added: added ?? this.added,
    value: value ?? this.value,
    currency: currency ?? this.currency,
    duplicates: duplicates ?? this.duplicates,
    everOwned: everOwned ?? this.everOwned,
    since: since ?? this.since,
    note: note ?? this.note,
    photo: photo,
    photoAt: photoAt,
    extra: extra,
  );

  /// The key in [extra] that [photoCutout] reads.
  static const String photoCutoutKey = 'photoCutout';

  /// [extra] for a new photo: the cut-out flag belongs to one photo file, so
  /// it never carries over to the next. [cutout] sets it for the new one.
  Map<String, Object?> _extraForPhoto({bool cutout = false}) => {
    for (final e in extra.entries)
      if (e.key != photoCutoutKey && e.key != 'photo' && e.key != 'photoAt')
        e.key: e.value,
    if (cutout) photoCutoutKey: true,
  };

  /// Same entry with the photo at [path] (see [photo]), saved at [at]. The
  /// old photo's cut-out flag is dropped; [cutout] says the new photo is a
  /// baked cut-out.
  CollectionEntry withPhoto(String path, int at, {bool cutout = false}) =>
      CollectionEntry(
        mark: mark,
        added: added,
        value: value,
        currency: currency,
        duplicates: duplicates,
        everOwned: everOwned,
        since: since,
        note: note,
        photo: path,
        photoAt: at,
        extra: _extraForPhoto(cutout: cutout),
      );

  /// Same entry with its photo file at [path], everything else (the save time,
  /// the cut-out flag) unchanged. Used when the file is converted to another
  /// format.
  CollectionEntry withPhotoPath(String path) => CollectionEntry(
    mark: mark,
    added: added,
    value: value,
    currency: currency,
    duplicates: duplicates,
    everOwned: everOwned,
    since: since,
    note: note,
    photo: path,
    photoAt: photoAt,
    extra: extra,
  );

  /// Same entry with no photo.
  CollectionEntry withoutPhoto() => CollectionEntry(
    mark: mark,
    added: added,
    value: value,
    currency: currency,
    duplicates: duplicates,
    everOwned: everOwned,
    since: since,
    note: note,
    extra: _extraForPhoto(),
  );

  /// Same entry with no value (and so back to the default currency).
  CollectionEntry withoutValue() => CollectionEntry(
    mark: mark,
    added: added,
    duplicates: duplicates,
    everOwned: everOwned,
    since: since,
    note: note,
    photo: photo,
    photoAt: photoAt,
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
    since: since,
    photo: photo,
    photoAt: photoAt,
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
    'ownedSince': ?since.toJson(),
    'note': ?note,
    'photo': ?photo,
    'photoAt': ?photoAt,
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
      other.since == since &&
      other.note == note &&
      other.photo == photo &&
      other.photoAt == photoAt &&
      _sameMap(other.extra, extra);

  @override
  int get hashCode => Object.hash(
    mark,
    added,
    value,
    currency,
    duplicates,
    everOwned,
    since,
    note,
    photo,
    photoAt,
  );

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
