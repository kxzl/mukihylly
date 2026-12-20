/// Values set at build time.
abstract final class AppConfig {
  /// The address of `manifest.json`, set with
  /// `--dart-define=CATALOG_URL=https://<host>/manifest.json`. The catalog,
  /// the image pack, the vectors and the model are named relative to it. It is
  /// a public address, not a secret. Empty by default: the app then fetches
  /// nothing and uses what is on the phone. The release build passes the live
  /// address (`tools/publish/README.md`).
  static const String catalogUrl = String.fromEnvironment('CATALOG_URL');

  /// Tips ("Say thanks") are off in the first release (docs/SPEC.md, section
  /// 4, Support). Build with `--dart-define=TIPS=true` to turn them on.
  static const bool tipsEnabled = bool.fromEnvironment('TIPS');

  /// The public source repository, shown on the About screen.
  static const String sourceUrl = 'https://github.com/kxzl/mukihylly';

  /// Where to contact the maintainer or report a picture (GitHub issues).
  static const String reportUrl = 'https://github.com/kxzl/mukihylly/issues';

  /// Where a person becomes a sponsor (GitHub Sponsors). Sponsoring unlocks
  /// nothing in the app.
  static const String sponsorUrl = 'https://github.com/sponsors/kxzl';
}
