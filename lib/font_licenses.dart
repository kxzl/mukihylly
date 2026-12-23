import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The licence files that sit beside the bundled fonts, with the font each one
/// belongs to. Both are the SIL Open Font Licence 1.1. Keep in step with the
/// `assets:` list in `pubspec.yaml`.
const Map<String, String> fontLicenseFiles = {
  'Patrick Hand': 'assets/fonts/OFL-PatrickHand.txt',
  'Nunito': 'assets/fonts/OFL-Nunito.txt',
};

/// The notice and licence of the model the camera downloads: DINOv2-small,
/// Apache License 2.0, converted and quantised.
const Map<String, String> modelLicenseFiles = {
  'DINOv2-small': 'assets/licenses/DINOv2.txt',
};

/// Adds the licence of each bundled font and of the camera's model to
/// Flutter's licence registry, so the licence page (opened from About) shows
/// them with the package licences.
///
/// Only registers a collector: nothing is read until the page opens.
void registerFontLicenses({AssetBundle? bundle}) {
  final files = {...fontLicenseFiles, ...modelLicenseFiles};
  for (final MapEntry(key: name, value: path) in files.entries) {
    LicenseRegistry.addLicense(() async* {
      final text = await (bundle ?? rootBundle).loadString(path);
      yield LicenseEntryWithLineBreaks(<String>[name], text);
    });
  }
}
