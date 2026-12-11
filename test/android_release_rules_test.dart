import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A release build runs R8, which strips ML Kit classes that are loaded by
/// reflection. A debug build and the tests do not show it, so the keep rules
/// and their use by the release build are checked here.
void main() {
  test('the release build uses the ML Kit keep rules', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final release = RegExp(r'release\s*\{[^}]*\}')
        .firstMatch(gradle)!
        .group(0)!;

    expect(release, contains('proguardFiles("proguard-rules.pro")'));
  });

  test('the keep rules cover ML Kit and its Play services internals', () {
    final rules = File('android/app/proguard-rules.pro').readAsStringSync();

    expect(rules, contains('-keep class com.google.mlkit.** { *; }'));
    expect(
      rules,
      contains('-keep class com.google.android.gms.internal.mlkit_** { *; }'),
    );
  });

  test('the manifest asks for the camera and does not require one', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(manifest, contains('android.permission.CAMERA'));
    expect(
      manifest,
      contains(
        'android:name="android.hardware.camera" android:required="false"',
      ),
    );
  });

  test('the manifest drops the microphone the camera plugin adds', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(
      manifest,
      contains(
        '<uses-permission android:name="android.permission.RECORD_AUDIO" '
        'tools:node="remove"/>',
      ),
    );
    expect(
      manifest,
      contains(
        '<uses-feature android:name="android.hardware.microphone" '
        'tools:node="remove"/>',
      ),
    );
  });
}
