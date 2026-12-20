import 'eur_rates.dart';
import 'mug.dart';

/// The catalog has a format number this app cannot read.
class UnsupportedCatalogSchema implements Exception {
  const UnsupportedCatalogSchema(this.schema);

  /// The value found in the `schema` field.
  final Object schema;

  @override
  String toString() => 'UnsupportedCatalogSchema: $schema';
}

/// The mug catalog (`docs/SPEC.md`, section 6).
class Catalog {
  const Catalog({
    this.schema = 1,
    required this.version,
    this.updated,
    this.eurRates,
    required this.mugs,
  });

  /// Throws [UnsupportedCatalogSchema] for an unknown `schema` and a
  /// [FormatException] if `mugs` is not a list. A mug that cannot be read is
  /// skipped, as is one that repeats an earlier `id`. A missing `version` reads as 0: it never rejects a catalog.
  factory Catalog.fromJson(Map<String, dynamic> json) {
    final Object schema = json['schema'] ?? 1;
    if (schema is! int || !_knownSchemas.contains(schema)) {
      throw UnsupportedCatalogSchema(schema);
    }
    final entries = json['mugs'];
    if (entries is! List) {
      throw const FormatException('Catalog "mugs" is missing or not a list');
    }
    final mugs = <Mug>[];
    final ids = <String>{};
    for (final entry in entries) {
      if (entry is! Map<String, dynamic>) continue;
      try {
        final mug = Mug.fromJson(entry);
        if (ids.add(mug.id)) mugs.add(mug);
      } on FormatException {
        continue;
      }
    }
    final version = json['version'];
    final updated = json['updated'];
    return Catalog(
      schema: schema,
      version: version is int ? version : 0,
      updated: updated is String ? updated : null,
      eurRates: EurRates.tryFromJson(json['eur_rates']),
      mugs: List.unmodifiable(mugs),
    );
  }

  /// Schema 2 only adds optional fields, which this model ignores.
  static const Set<int> _knownSchemas = {1, 2};

  /// The format number.
  final int schema;

  /// The data version. It goes up on every publish.
  final int version;
  final String? updated;

  /// The optional `eur_rates` object, already checked for sane values. Null
  /// when the catalog has none: the app then uses [EurRates.builtIn].
  final EurRates? eurRates;
  final List<Mug> mugs;

  Map<String, dynamic> toJson() => {
    'schema': schema,
    'version': version,
    'updated': ?updated,
    'eur_rates': ?eurRates?.toJson(),
    'mugs': [for (final mug in mugs) mug.toJson()],
  };
}
