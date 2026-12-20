/// Rough rates from EUR, the catalog currency, for the currencies the app
/// shows. A value typed by the user keeps the currency it was typed in (owner
/// decision, 2026-12-08, Q11); these rates only convert it for display, for
/// the Overview total and for the catalog's rough guide.
///
/// The catalog may carry a fresher set in an optional `eur_rates` object. A
/// rate from it counts only when it is a positive finite number within
/// [tolerance] of the built-in one; any other rate falls back to the built-in.
class EurRates {
  const EurRates._(this._perEur, {this.updated});

  /// The fixed rates the app ships with. Used when the catalog has none.
  static const EurRates builtIn = EurRates._(_builtInPerEur);

  static const Map<String, double> _builtInPerEur = {
    'EUR': 1,
    'NOK': 11.6,
    'SEK': 11.2,
  };

  /// A catalog rate may differ from the built-in one by this fraction.
  static const double tolerance = 0.5;

  /// Reads the `eur_rates` value of a catalog: an object such as
  /// `{"NOK": 11.48, "SEK": 11.05, "updated": "2026-12-20"}`. Anything that is
  /// not an object gives null. Unknown keys and unusable rates are dropped, so
  /// the result always has a sane rate for every known currency.
  static EurRates? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final perEur = Map<String, double>.of(_builtInPerEur);
    for (final code in _builtInPerEur.keys) {
      if (code == 'EUR') continue;
      final value = json[code];
      final base = _builtInPerEur[code]!;
      if (value is num &&
          value.isFinite &&
          value > base * (1 - tolerance) &&
          value < base * (1 + tolerance)) {
        perEur[code] = value.toDouble();
      }
    }
    final updated = json['updated'];
    return EurRates._(perEur, updated: updated is String ? updated : null);
  }

  final Map<String, double> _perEur;

  /// The date the rates were fetched (`updated` in the catalog), if given.
  final String? updated;

  /// The rate from EUR to the currency with ISO [code], or null if the app has
  /// no rate for it (a code a newer app version wrote).
  double? of(String code) => _perEur[code];

  /// The accepted rates (NOK, SEK) and [updated], as `eur_rates` carries them.
  Map<String, dynamic> toJson() => {
    for (final MapEntry(:key, :value) in _perEur.entries)
      if (key != 'EUR') key: value,
    'updated': ?updated,
  };

  @override
  bool operator ==(Object other) =>
      other is EurRates &&
      other.updated == updated &&
      other._perEur.length == _perEur.length &&
      _perEur.entries.every((e) => other._perEur[e.key] == e.value);

  @override
  int get hashCode => Object.hash(updated, Object.hashAll(_perEur.values));
}
