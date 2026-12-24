// tools/release/make_upload_key.sh, run with a fake home, a fake password
// dialog and a fake keytool: no real key is ever made.
@TestOn('posix')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('muki-key'));
  tearDown(() => tmp.deleteSync(recursive: true));

  void tool(String path, String body) {
    File('${tmp.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/bash\n$body\n');
    Process.runSync('chmod', ['+x', '${tmp.path}/$path']);
  }

  /// A JDK at [at] whose keytool says its own path into the keystore.
  void jdk(String at) => tool(
    '$at/bin/keytool',
    r'''
[ "$1" = "-help" ] && exit 0
while [ $# -gt 0 ]; do [ "$1" = "-keystore" ] && echo "$0" > "$2"; shift; done''',
  );

  ProcessResult run({String? javaHome}) {
    final script = 'repo/tools/release/make_upload_key.sh';
    File('${tmp.path}/$script')
      ..createSync(recursive: true)
      ..writeAsStringSync(
        File('tools/release/make_upload_key.sh').readAsStringSync(),
      );
    Directory('${tmp.path}/repo/android').createSync(recursive: true);
    tool('bin/osascript', 'echo asked >> "${tmp.path}/asked"; echo password1');
    // The macOS stub: there, and failing.
    tool('bin/keytool', 'echo "Unable to locate a Java Runtime" >&2; exit 1');
    return Process.runSync(
      '/bin/bash',
      ['${tmp.path}/$script'],
      includeParentEnvironment: false,
      environment: {
        'HOME': '${tmp.path}/home',
        'PATH': '${tmp.path}/bin:/usr/bin:/bin',
        'MUKI_BREW_OPT': '${tmp.path}/opt',
        'JAVA_HOME': ?javaHome,
      },
    );
  }

  String madeBy() =>
      File('${tmp.path}/home/.config/mukihylly-release/upload-keystore.jks')
          .readAsStringSync();

  test('a working JAVA_HOME is used', () {
    jdk('java');
    jdk('opt/openjdk@21');
    final result = run(javaHome: '${tmp.path}/java');
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(madeBy(), contains('/java/bin/keytool'));
    expect(
      File('${tmp.path}/repo/android/key.properties').readAsStringSync(),
      contains('storePassword=password1'),
    );
  });

  for (final version in ['21', '17']) {
    test('else Homebrew openjdk@$version, also past a broken JAVA_HOME', () {
      jdk('opt/openjdk@$version');
      final result = run(javaHome: '${tmp.path}/gone');
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(madeBy(), contains('openjdk@$version'));
    });
  }

  test('with no Java it stops before it asks for a password', () {
    final result = run();
    expect(result.exitCode, isNot(0));
    expect(result.stderr, contains('brew install openjdk@17'));
    expect(File('${tmp.path}/asked').existsSync(), isFalse);
    expect(Directory('${tmp.path}/home/.config').existsSync(), isFalse);
  });
}
