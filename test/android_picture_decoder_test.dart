import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Kotlin side has no tests of its own, so this reads the source of
/// `PictureDecoder.kt` for what a phone would show only now and then.
void main() {
  final kotlin = File(
    'android/app/src/main/kotlin/no/slob/mukihylly/PictureDecoder.kt',
  ).readAsStringSync();

  /// One function, up to the next.
  String function(String name) {
    final start = kotlin.indexOf('fun $name(');
    expect(start, isNot(-1), reason: name);
    final end = kotlin.indexOf(' fun ', start);
    return kotlin.substring(start, end == -1 ? kotlin.length : end);
  }

  test('before Android 9 the answer is null, and nothing is decoded', () {
    final body = function('handle');
    final gate = body.indexOf('SDK_INT < Build.VERSION_CODES.P');
    expect(gate, isNot(-1));
    expect(body.indexOf('result.success(null)'), greaterThan(gate));
    expect(body.indexOf('ImageDecoder.'), greaterThan(gate));
  });

  test('it scales while it decodes, into memory the app can read', () {
    final body = function('decode');
    expect(body, contains('ImageDecoder.ALLOCATOR_SOFTWARE'));
    expect(body, contains('ColorSpace.Named.SRGB'));
    expect(body, contains('decoder.setTargetSize('));
  });

  test('HEIC: mirrored before Android 16, a second way on 16 only', () {
    expect(function('handle'), contains('load(path, maxSide)'));
    // My photo asks for sRGB, as before.
    expect(function('handle'), isNot(contains('ownColours')));
    expect(
      function('load'),
      contains('HEIF -> decodeHeif(path, maxSide, ownColours)'),
    );
    final body = function('decodeHeif');
    final before = body.indexOf('SDK_INT < Build.VERSION_CODES.BAKLAVA');
    final after = body.indexOf('SDK_INT > Build.VERSION_CODES.BAKLAVA');
    final factory = body.indexOf(
      'decodeWithFactory(path, maxSide, ownColours)',
    );
    expect(before, isNot(-1));
    expect(
      body.substring(before, after),
      contains(
        'mirrored(decode(source, maxSide, ownColours), orientationOf(path))',
      ),
    );
    expect(factory, greaterThan(body.indexOf('catch (e: IOException)')));
    expect(factory, greaterThan(after));
  });

  test('the second way samples, scales and turns', () {
    final body = function('decodeWithFactory');
    expect(body, contains('sampled(path, maxSide, options)'));
    expect(function('sampled'), contains('inSampleSize *= 2'));
    expect(
      body.indexOf('postScale('),
      lessThan(body.indexOf('postRotate(rotationOf(path)')),
    );
  });

  test('the size is read from the header, on Android 9 and newer only', () {
    final handle = function('handle');
    expect(
      handle.indexOf('size(path, result)'),
      greaterThan(handle.indexOf('result.success(null)')),
    );
    final body = function('size');
    expect(body, contains('boundsOf(path)'));
    expect(body, isNot(contains('decode')));
    expect(kotlin, contains('private fun boundsOf'));
    expect(kotlin, contains('inJustDecodeBounds = true'));
  });

  test('no memory is a failed picture, also while it is sent', () {
    expect(function('handle'), contains('catch (e: Throwable)'));
    expect(function('send'), contains('catch (e: OutOfMemoryError)'));
  });
}
