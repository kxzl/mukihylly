import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/font_licenses.dart';

/// Hands out the licence files from the project folder, so no asset bundle of
/// the test run is needed.
class _FakeBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      throw UnsupportedError('only text is read');

  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      'licence at $key';
}

void main() {
  test('the map names both fonts', () {
    expect(fontLicenseFiles.keys, containsAll(['Patrick Hand', 'Nunito']));
  });

  test(
    'registerFontLicenses adds an entry for Patrick Hand and Nunito',
    () async {
      registerFontLicenses(bundle: _FakeBundle());
      final entries = await LicenseRegistry.licenses.toList();
      final byPackage = {
        for (final e in entries) ...{
          for (final p in e.packages)
            p: e.paragraphs.map((x) => x.text).join(' '),
        },
      };
      expect(byPackage.keys, containsAll(['Patrick Hand', 'Nunito']));
      expect(byPackage['Patrick Hand'], contains('OFL-PatrickHand.txt'));
      expect(byPackage['Nunito'], contains('OFL-Nunito.txt'));
    },
  );

  test('the permission for the Google libraries is on the page', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFontLicenses();
    final entry = await LicenseRegistry.licenses.lastWhere(
      (e) => e.packages.contains('mukihylly'),
    );
    final text = entry.paragraphs.map((p) => p.text).join(' ');
    expect(text, contains('section 7'));
    expect(text, contains('Google Play services'));
  });

  test(
    'the camera model is named, with its licence and what changed',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      registerFontLicenses();
      // The newest entry: the one above, with the fake bundle, stays listed.
      final entry = await LicenseRegistry.licenses.lastWhere(
        (e) => e.packages.contains('DINOv2-small'),
      );
      final text = entry.paragraphs.map((p) => p.text).join(' ');
      expect(text, contains('Apache License'));
      expect(text, contains('Modified for this app'));
      expect(text, contains('END OF TERMS AND CONDITIONS'));
    },
  );
}
