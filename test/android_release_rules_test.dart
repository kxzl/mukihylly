import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A cheap guard, not proof: these are text checks of the Gradle, rules and
/// manifest files. They fail if someone deletes a line; they do not show that
/// R8 keeps the classes or that the merged manifest is right. That check is on
/// the built APK (docs: `aapt2 dump badging` shows no RECORD_AUDIO and
/// `camera.any` under uses-feature-not-required; the phone-test checklist
/// starts the cutout in a release build).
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
    expect(
      manifest,
      contains(
        '<uses-feature android:name="android.hardware.camera.any" '
        'android:required="false" tools:node="replace"/>',
      ),
    );
  });

  test(
    'the manifest drops the microphone permission the camera plugin adds',
    () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();

      expect(
        manifest,
        contains(
          '<uses-permission android:name="android.permission.RECORD_AUDIO" '
          'tools:node="remove"/>',
        ),
      );
    },
  );

  test('the manifest drops the storage permissions the camera plugin adds', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    for (final name in ['WRITE_EXTERNAL_STORAGE', 'READ_EXTERNAL_STORAGE']) {
      expect(
        manifest,
        contains(
          '<uses-permission android:name="android.permission.$name" '
          'tools:node="remove"/>',
        ),
      );
    }
  });

  test('no change of the screen or of its settings restarts the page', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final handled = RegExp(r'android:configChanges="([^"]*)"')
        .firstMatch(manifest)!
        .group(1)!
        .split('|');

    // Folding and unfolding, turning, splitting, a second display with other
    // colours, a keyboard or mouse.
    for (final change in [
      'orientation',
      'screenSize',
      'smallestScreenSize',
      'screenLayout',
      'density',
      'colorMode',
      'touchscreen',
      'keyboard',
      'navigation',
      'grammaticalGender',
    ]) {
      expect(handled, contains(change));
    }
    // Flutter reads the phone's bold text only when the activity starts, so
    // that change must start it again.
    expect(handled, isNot(contains('fontWeightAdjustment')));
  });
}
