import 'package:flutter/foundation.dart';

import '../l10n/l10n.dart';

/// The kind of release a mug is.
enum MugEdition { regular, seasonal, limited }

/// A rough value range for a mug. A guide, not a valuation.
class ValueHint {
  const ValueHint({
    required this.low,
    required this.high,
    required this.currency,
  });

  final num low;
  final num high;

  /// ISO currency code.
  final String currency;

  /// Reads a `value_hint`, or returns null if any part is missing or wrong.
  /// A number that is not finite is wrong: it cannot be written back as JSON.
  static ValueHint? tryFromJson(Object? json) {
    if (json
        case {
          'low': final num low,
          'high': final num high,
          'currency': final String currency,
        }
        when low.isFinite && high.isFinite && currency.isNotEmpty) {
      return ValueHint(low: low, high: high, currency: currency);
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'low': low,
    'high': high,
    'currency': currency,
  };

  @override
  bool operator ==(Object other) =>
      other is ValueHint &&
      other.low == low &&
      other.high == high &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(low, high, currency);
}

/// One mug in the catalog (`docs/SPEC.md`, section 6).
class Mug {
  const Mug({
    required this.id,
    required this.name,
    this.year,
    this.retired,
    this.sizeL,
    this.shop,
    this.edition = MugEdition.regular,
    this.series,
    this.aliases = const [],
    this.image,
    this.sourceUrl,
    this.valueHint,
    this.description,
    this.names = const {},
    this.seriesNames = const {},
    this.descriptions = const {},
    this.nameJoints = const [],
    this.photoCredit,
  });

  /// Throws a [FormatException] if `id` or `name` is missing, or `id` has
  /// anything but lowercase letters, digits and hyphens. An optional field with
  /// the wrong type reads as missing. Unknown fields are ignored.
  factory Mug.fromJson(Map<String, dynamic> json) {
    final id = _required(json, 'id');
    // Ids become file names, so nothing like "../" may pass.
    if (!_idPattern.hasMatch(id)) {
      throw FormatException('Mug has a bad "id"', id);
    }
    return Mug(
      id: id,
      name: _required(json, 'name'),
      year: _optional<int>(json, 'year'),
      retired: _optional<int>(json, 'retired'),
      sizeL: switch (json['size_l']) {
        final num size when size > 0 && size.isFinite => size,
        _ => null,
      },
      shop: _optional<String>(json, 'shop'),
      edition:
          MugEdition.values.asNameMap()[json['edition']] ?? MugEdition.regular,
      series: _optional<String>(json, 'series'),
      aliases: switch (json['aliases']) {
        final List<dynamic> list => [...list.whereType<String>()],
        _ => const [],
      },
      image: _optional<String>(json, 'image'),
      sourceUrl: _optional<String>(json, 'source_url'),
      valueHint: ValueHint.tryFromJson(json['value_hint']),
      description: _optional<String>(json, 'description'),
      names: _translations(json, 'name'),
      seriesNames: _translations(json, 'series'),
      descriptions: _translations(json, 'description'),
      nameJoints: switch (json['name_joints']) {
        final List<dynamic> list => [...list.whereType<String>()],
        _ => const [],
      },
      photoCredit: _optional<String>(json, 'photo_credit'),
    );
  }

  /// The `<field>_<code>` entries of [json] (`name_nb`), by language code.
  /// Only the languages the app offers are read; an empty or non-text value
  /// reads as missing.
  static Map<String, String> _translations(
    Map<String, dynamic> json,
    String field,
  ) {
    Map<String, String>? found;
    for (final code in L10n.supported) {
      if (code == 'en') continue;
      final value = json['${field}_$code'];
      if (value is String && value.trim().isNotEmpty) {
        (found ??= {})[code] = value;
      }
    }
    return found ?? const {};
  }

  static final RegExp _idPattern = RegExp(r'^[a-z0-9-]+$');

  final String id;
  final String name;

  /// The year the mug came out.
  final int? year;

  /// The year the mug was last sold.
  final int? retired;

  /// How much the mug holds, in litres; over 0.
  final num? sizeL;

  /// What the maker's shop said when the catalog was made: `in_stock`,
  /// `sold_out` or `coming_soon`. Null: not known.
  final String? shop;
  final MugEdition edition;
  final String? series;

  /// Other names the mug is sold or known by. Only for searching.
  final List<String> aliases;

  /// A file name inside the image pack.
  final String? image;
  final String? sourceUrl;
  final ValueHint? valueHint;

  /// A short English text about the mug, or null.
  final String? description;

  /// The name in other languages, by code (`nb`). English is [name].
  final Map<String, String> names;

  /// The series in other languages, by code. English is [series].
  final Map<String, String> seriesNames;

  /// The description in other languages, by code. English is [description].
  final Map<String, String> descriptions;

  /// Words of the names with a `|` at each good place to break them, such as
  /// `Sail|boat`. Only for laying out a long name (`breakLongWords`).
  final List<String> nameJoints;

  /// Who took the catalog picture, when it is a collector's own photo: plain
  /// text from a stranger, checked by the catalog build. Empty: they gave no
  /// name. Null: not a collector's photo. The page shows a name only when the
  /// picture's pack entry has the same one (`CatalogImages.creditOf`).
  final String? photoCredit;

  /// The name in the language in use, or the English [name].
  String get localName => names[L10n.language] ?? name;

  /// The series in the language in use, or the English [series]. The English
  /// [series] stays the key for filters and routes.
  String? get localSeries => seriesNames[L10n.language] ?? series;

  /// The description in the language in use, or the English one, or null.
  String? get localDescription => descriptions[L10n.language] ?? description;

  /// True only when the catalog says so: no end year does not mean it.
  bool get inShops => retired == null && shop == 'in_stock';

  bool get isSeasonalOrLimited => edition != MugEdition.regular;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'year': ?year,
    'retired': ?retired,
    'size_l': ?sizeL,
    'shop': ?shop,
    'edition': edition.name,
    'series': ?series,
    if (aliases.isNotEmpty) 'aliases': aliases,
    'image': ?image,
    'source_url': ?sourceUrl,
    'value_hint': ?valueHint?.toJson(),
    'description': ?description,
    for (final MapEntry(:key, :value) in names.entries) 'name_$key': value,
    for (final MapEntry(:key, :value) in seriesNames.entries)
      'series_$key': value,
    for (final MapEntry(:key, :value) in descriptions.entries)
      'description_$key': value,
    if (nameJoints.isNotEmpty) 'name_joints': nameJoints,
    'photo_credit': ?photoCredit,
  };

  @override
  bool operator ==(Object other) =>
      other is Mug &&
      other.id == id &&
      other.name == name &&
      other.year == year &&
      other.retired == retired &&
      other.sizeL == sizeL &&
      other.shop == shop &&
      other.edition == edition &&
      other.series == series &&
      listEquals(other.aliases, aliases) &&
      other.image == image &&
      other.sourceUrl == sourceUrl &&
      other.valueHint == valueHint &&
      other.description == description &&
      _sameMap(other.names, names) &&
      _sameMap(other.seriesNames, seriesNames) &&
      _sameMap(other.descriptions, descriptions) &&
      listEquals(other.nameJoints, nameJoints) &&
      other.photoCredit == photoCredit;

  @override
  int get hashCode => Object.hash(
    Object.hash(id, photoCredit),
    name,
    year,
    retired,
    sizeL,
    shop,
    edition,
    series,
    Object.hashAll(aliases),
    image,
    sourceUrl,
    valueHint,
    description,
    Object.hashAllUnordered(
      names.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(
      seriesNames.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(
      descriptions.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAll(nameJoints),
  );

  static bool _sameMap(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final MapEntry(:key, :value) in a.entries) {
      if (b[key] != value) return false;
    }
    return true;
  }

  static String _required(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is String && value.isNotEmpty) return value;
    throw FormatException('Mug has no "$key"');
  }

  static T? _optional<T>(Map<String, dynamic> json, String key) {
    final value = json[key];
    return value is T ? value : null;
  }
}
