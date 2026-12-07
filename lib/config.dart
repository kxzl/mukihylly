/// Values set at build time.
abstract final class AppConfig {
  /// Where the catalog is fetched from, set with
  /// `--dart-define=CATALOG_URL=...`. Empty by default: the app then fetches
  /// nothing and uses what is on the phone.
  static const String catalogUrl = String.fromEnvironment('CATALOG_URL');
}
