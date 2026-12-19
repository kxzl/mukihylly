/// Values set at build time.
abstract final class AppConfig {
  /// Where the catalog is fetched from, set with
  /// `--dart-define=CATALOG_URL=...`. Empty by default: the app then fetches
  /// nothing and uses what is on the phone.
  static const String catalogUrl = String.fromEnvironment('CATALOG_URL');

  /// Tips ("Say thanks") are off in the first release (docs/SPEC.md, section
  /// 4, Support). Build with `--dart-define=TIPS=true` to turn them on.
  static const bool tipsEnabled = bool.fromEnvironment('TIPS');

  /// The public source repository, shown on the About screen.
  static const String sourceUrl = 'https://github.com/kxzl/mukihylly';

  /// Where to contact the maintainer or report a picture (GitHub issues).
  static const String reportUrl = 'https://github.com/kxzl/mukihylly/issues';
}
