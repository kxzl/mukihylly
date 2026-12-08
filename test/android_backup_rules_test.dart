import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The documents folder as the app data root sees it (path_provider on Android
/// gives `<data>/app_flutter`).
const String docs = 'app_flutter';

const Set<String> included = {'$docs/user_data.json', '$docs/photos/'};

const Set<String> excluded = {
  '$docs/catalog/',
  '$docs/image_pack/',
  '$docs/vectors/',
  '$docs/models/',
};

/// `(tag, path)` pairs of every include and exclude element in [xml].
List<(String, String)> rules(String xml) => [
  for (final m in RegExp(
    r'<(include|exclude)\s+domain="root"\s+path="([^"]+)"\s*/>',
  ).allMatches(xml))
    (m[1]!, m[2]!),
];

void expectExactRules(String xml) {
  final all = rules(xml);
  expect({
    for (final r in all)
      if (r.$1 == 'include') r.$2,
  }, included);
  expect({
    for (final r in all)
      if (r.$1 == 'exclude') r.$2,
  }, excluded);
  // No other include or exclude element, in any other form.
  expect(RegExp(r'<(include|exclude)\b').allMatches(xml).length, all.length);
}

void main() {
  const res = 'android/app/src/main/res/xml';

  test('the manifest turns on Auto Backup with both rule files', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:allowBackup="true"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
  });

  test('backup_rules.xml (Android 11 and older) has exactly the paths', () {
    final xml = File('$res/backup_rules.xml').readAsStringSync();
    expect(xml, contains('<full-backup-content>'));
    expectExactRules(xml);
  });

  test('data_extraction_rules.xml (Android 12 and newer) has exactly them', () {
    final xml = File('$res/data_extraction_rules.xml').readAsStringSync();
    for (final section in ['cloud-backup', 'device-transfer']) {
      final match = RegExp(
        '<$section>(.*?)</$section>',
        dotAll: true,
      ).firstMatch(xml);
      expect(match, isNotNull, reason: section);
      expectExactRules(match![1]!);
    }
  });
}
