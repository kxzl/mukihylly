import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Kotlin side has no tests of its own, so this reads the source of
/// `CleanPhoto.kt` for what a phone would show only now and then.
void main() {
  const folder = 'android/app/src/main/kotlin/no/slob/mukihylly';
  final kotlin = File('$folder/CleanPhoto.kt').readAsStringSync();

  /// One function, up to the next.
  String function(String name) {
    final start = kotlin.indexOf('fun $name(');
    expect(start, isNot(-1), reason: name);
    final end = kotlin.indexOf(' fun ', start);
    return kotlin.substring(start, end == -1 ? kotlin.length : end);
  }

  test('it decodes with the picture decoder, not with one of its own', () {
    final body = function('clean');
    expect(body, contains('decoder.load(inPath, maxSide, ownColours = true)'));
    expect(body, contains('decoder.loadOld(inPath, maxSide)'));
    expect(kotlin, isNot(contains('ImageDecoder.')));
  });

  test('nothing is decoded for a folder that Dart has deleted', () {
    final body = function('clean');
    final gate = body.indexOf('out.parentFile?.isDirectory != true) throw');
    expect(gate, isNot(-1));
    expect(gate, lessThan(body.indexOf('decoder.load')));
  });

  test('the copy is a new picture on white, without a gain map', () {
    final body = function('onWhite');
    expect(body, contains('Bitmap.createBitmap('));
    expect(body, contains('drawColor(Color.WHITE)'));
    expect(body, contains('flat.gainmap = null'));
    expect(function('clean'), contains('write(flat, out, maxBytes)'));
  });

  test('no file is copied, and the half-written one goes', () {
    for (final way in ['copyTo', 'copyRecursively', 'Files.copy']) {
      expect(kotlin, isNot(contains(way)));
    }
    final body = function('write');
    expect(body, contains('Bitmap.CompressFormat.JPEG'));
    expect(body, contains(RegExp(r'finally \{\s*part\.delete\(\)')));
    expect(kotlin, contains('intArrayOf(95, 90, 85)'));
  });

  test('no memory is a refused photo, and no message leaves', () {
    final body = function('handle');
    expect(body, contains('catch (e: Throwable)'));
    expect(kotlin, isNot(contains('e.message')));
  });

  test('a HEIC keeps its own colours until it is drawn', () {
    final decoder = File('$folder/PictureDecoder.kt').readAsStringSync();
    expect(decoder, contains('if (!ownColours) decoder.setTargetColorSpace('));
    expect(
      decoder,
      contains('if (!ownColours) options.inPreferredColorSpace ='),
    );
    expect(function('onWhite'), contains('Bitmap.Config.ARGB_8888'));
  });

  test('only the first colour box of a HEIC counts', () {
    // Not [function]: it would stop at the local `fun number`.
    final body = kotlin.substring(
      kotlin.indexOf('fun namesP3('),
      kotlin.indexOf('fun p3ToSrgb('),
    );
    expect('indexOf("colr"'.allMatches(body), hasLength(1));
    expect(body, isNot(contains('while')));
    expect(body, contains('number(at + 8) == 12 && number(at + 10) == 13'));
  });

  test('the channel is registered', () {
    expect(
      File('$folder/MainActivity.kt').readAsStringSync(),
      contains('CleanPhoto.CHANNEL'),
    );
    expect(kotlin, contains('no.slob.mukihylly/clean_photo'));
  });
}
