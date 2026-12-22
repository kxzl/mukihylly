import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Kotlin side has no tests of its own, so this reads the source: asking
/// for the permission must not touch the folder. A listing that fails (Drive
/// offline) would read as "folder lost, pick it again".
void main() {
  test('stillAllowed asks for the permission and lists nothing', () {
    final source = File(
      'android/app/src/main/kotlin/dev/example/mukihylly/FolderCopy.kt',
    ).readAsStringSync();
    final start = source.indexOf('private fun stillAllowed(');
    final body = source.substring(
      start,
      source.indexOf('private fun', start + 1),
    );

    expect(body, contains('persistedUriPermissions'));
    expect(body, isNot(contains('children(')));
    expect(body, isNot(contains('query(')));
  });
}
