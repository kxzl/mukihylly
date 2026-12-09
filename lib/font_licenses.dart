import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The licence files that sit beside the bundled fonts, with the font each one
/// belongs to. Both are the SIL Open Font Licence 1.1. Keep in step with the
/// `assets:` list in `pubspec.yaml`.
const Map<String, String> fontLicenseFiles = {
  'Patrick Hand': 'assets/fonts/OFL-PatrickHand.txt',
  'Nunito': 'assets/fonts/OFL-Nunito.txt',
};

/// Adds the licence of each bundled font to Flutter's licence registry, so the
/// licence page (opened from About) shows them with the package licences.
///
/// Only registers a collector: nothing is read until the page opens.
void registerFontLicenses({AssetBundle? bundle}) {
  for (final MapEntry(key: font, value: path) in fontLicenseFiles.entries) {
    LicenseRegistry.addLicense(() async* {
      final text = await (bundle ?? rootBundle).loadString(path);
      yield LicenseEntryWithLineBreaks(<String>[font], text);
    });
  }
}
