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
    this.edition = MugEdition.regular,
    this.series,
    this.image,
    this.sourceUrl,
    this.valueHint,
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
      edition:
          MugEdition.values.asNameMap()[json['edition']] ?? MugEdition.regular,
      series: _optional<String>(json, 'series'),
      image: _optional<String>(json, 'image'),
      sourceUrl: _optional<String>(json, 'source_url'),
      valueHint: ValueHint.tryFromJson(json['value_hint']),
    );
  }

  static final RegExp _idPattern = RegExp(r'^[a-z0-9-]+$');

  final String id;
  final String name;

  /// The year the mug came out.
  final int? year;

  /// The year the mug was last sold.
  final int? retired;
  final MugEdition edition;
  final String? series;

  /// A file name inside the image pack.
  final String? image;
  final String? sourceUrl;
  final ValueHint? valueHint;

  bool get inShops => retired == null;

  bool get isSeasonalOrLimited => edition != MugEdition.regular;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'year': ?year,
    'retired': ?retired,
    'edition': edition.name,
    'series': ?series,
    'image': ?image,
    'source_url': ?sourceUrl,
    'value_hint': ?valueHint?.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is Mug &&
      other.id == id &&
      other.name == name &&
      other.year == year &&
      other.retired == retired &&
      other.edition == edition &&
      other.series == series &&
      other.image == image &&
      other.sourceUrl == sourceUrl &&
      other.valueHint == valueHint;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    year,
    retired,
    edition,
    series,
    image,
    sourceUrl,
    valueHint,
  );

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
