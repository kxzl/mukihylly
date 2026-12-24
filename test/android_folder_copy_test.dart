import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Kotlin side has no tests of its own, so this reads the source: asking
/// for the permission must not touch the folder. A listing that fails (Drive
/// offline) would read as "folder lost, pick it again".
void main() {
  test('stillAllowed asks for the permission and lists nothing', () {
    final source = File(
      'android/app/src/main/kotlin/no/slob/mukihylly/FolderCopy.kt',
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

  test('a copy that was not written removes only a file it opened or one that '
      'is empty', () {
    final source = File(
      'android/app/src/main/kotlin/no/slob/mukihylly/FolderCopy.kt',
    ).readAsStringSync();
    final start = source.indexOf('private fun save(');
    expect(start, isNot(-1));
    final body = source.substring(
      start,
      source.indexOf('private fun', start + 1),
    );

    // The user may have chosen a copy that was there.
    expect(body, contains('if (opened || isEmpty(document))'));
    // The source is opened first: when it is gone, the target is untouched.
    expect(
      body.indexOf('inputStream()'),
      lessThan(body.indexOf('openOutputStream(')),
    );
    // Which file to write outlives the activity.
    expect(source, contains('state.putString(STATE_SAVE_PATH, savePath)'));
  });
}
