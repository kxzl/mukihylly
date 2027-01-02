import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appBuildName, appBuildNumber;

/// Values set at build time.
abstract final class AppConfig {
  /// The address of `manifest.json`, set with
  /// `--dart-define=CATALOG_URL=https://<host>/manifest.json`. The catalog,
  /// the image pack, the vectors and the model are named relative to it. It is
  /// a public address, not a secret. Empty by default: the app then fetches
  /// nothing and uses what is on the phone. The release build passes the live
  /// address (`tools/publish/README.md`).
  static const String catalogUrl = String.fromEnvironment('CATALOG_URL');

  /// False in a build that shows no catalog mug pictures
  /// (`--dart-define=MUKI_CATALOG_PICTURES=false`, for a store that wants
  /// rights to everything an app shows). No picture pack is then offered,
  /// downloaded or shown, also not one already on the phone. The manifest's
  /// `images_enabled` still counts: pictures show only if both allow it. The
  /// user's own photos are not touched.
  static bool get catalogPictures => debugCatalogPictures ?? _catalogPictures;
  static const bool _catalogPictures = bool.fromEnvironment(
    'MUKI_CATALOG_PICTURES',
    defaultValue: true,
  );

  /// Lets a test run as the other build. Null: what the build says.
  @visibleForTesting
  static bool? debugCatalogPictures;

  /// False in the Google Play build (`--dart-define=MUKI_SPONSORS=false`): the
  /// app then has no sponsor row, button, page, route or text, and does not
  /// download the sponsor list. A release build folds this to a constant.
  static bool get sponsors =>
      kDebugMode ? debugSponsors ?? _sponsors : _sponsors;
  static const bool _sponsors = bool.fromEnvironment(
    'MUKI_SPONSORS',
    defaultValue: true,
  );

  /// Lets a test run as the other build. Null: what the build says.
  @visibleForTesting
  static bool? debugSponsors;

  /// The relay that takes what the user sends with a Send button
  /// (`--dart-define=RELAY_URL=https://<host>`). Null when the build names
  /// none, or one that is not a plain `https` address: the app then sends
  /// nothing, and the pages that send are not there.
  static Uri? get relayUrl => kDebugMode
      ? debugRelayUrl ?? parseRelayUrl(_relayUrl)
      : parseRelayUrl(_relayUrl);
  static const String _relayUrl = String.fromEnvironment('RELAY_URL');

  /// Lets a test run as a build with a relay. Null: what the build says.
  @visibleForTesting
  static Uri? debugRelayUrl;

  /// [address] if it is an `https` host with nothing after it, else null.
  static Uri? parseRelayUrl(String address) {
    final uri = Uri.tryParse(address);
    if (uri == null ||
        !uri.isScheme('https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    return uri;
  }

  /// True in a build that may send a photo to the catalog
  /// (`--dart-define=MUKI_PHOTO_UPLOAD=true`) and has a [relayUrl]. The
  /// photo page can so be held back alone.
  static bool get photoUpload => _photoUpload && relayUrl != null;
  static const bool _photoUpload = bool.fromEnvironment('MUKI_PHOTO_UPLOAD');

  /// The public source repository, shown on the About screen.
  static const String sourceUrl = 'https://github.com/kxzl/mukihylly';

  /// The privacy policy, in the public repository.
  static const String privacyUrl = '$sourceUrl/blob/main/docs/privacy.md';

  /// Where to contact the maintainer or report a picture (GitHub issues).
  static const String reportUrl = 'https://github.com/kxzl/mukihylly/issues';

  /// The address About offers for e-mail: the one in docs/privacy.md. Testers
  /// need no GitHub account for it.
  static const String contactMail = 'roman@slob.no';

  /// The e-mail to [contactMail], with the app's version as its subject and
  /// nothing about the user or their mugs.
  static Uri contactMailUri({
    String? name = appBuildName,
    String? number = appBuildNumber,
  }) {
    final subject = [
      'Mukihylly',
      ?name,
      if (number != null) '($number)',
    ].join(' ');
    // Not `queryParameters`: that writes a space as "+", which mail apps show.
    return Uri(
      scheme: 'mailto',
      path: contactMail,
      query: 'subject=${Uri.encodeComponent(subject)}',
    );
  }

  /// Where a person becomes a sponsor (GitHub Sponsors). Sponsoring unlocks
  /// nothing in the app.
  static const String sponsorUrl = 'https://github.com/sponsors/kxzl';
}
