import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/mlkit_subject_segmenter.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';

void main() {
  test('only the ML Kit file imports the plugin', () {
    final importers = [
      for (final entity in Directory('lib').listSync(recursive: true))
        if (entity is File &&
            entity.path.endsWith('.dart') &&
            entity.readAsStringSync().contains('google_mlkit'))
          entity.path,
    ];

    expect(importers, ['lib/data/mlkit_subject_segmenter.dart']);
  });

  test('a phone that is not Android says unavailable, without the plugin', () {
    final segmenter = MlKitSubjectSegmenter(isAndroid: false);

    expect(
      segmenter.cut(File('/nonexistent/photo.jpg')),
      throwsA(isA<SegmenterUnavailable>()),
    );
  });

  test('warming up never throws, even without the plugin', () async {
    await MlKitSubjectSegmenter(isAndroid: false).warmUp();
    // On a test host the plugin is missing: the warm-up swallows that.
    await MlKitSubjectSegmenter(isAndroid: true).warmUp();
  });

  test('releasing is safe before any use and twice', () async {
    final segmenter = MlKitSubjectSegmenter(isAndroid: true);

    await segmenter.release();
    await segmenter.warmUp();
    await segmenter.release();
    await segmenter.release();
  });

  test('an unreadable photo is a failed cutout', () {
    final segmenter = MlKitSubjectSegmenter(isAndroid: true);

    expect(
      segmenter.cut(File('/nonexistent/photo.jpg')),
      throwsA(isA<CutoutFailed>()),
    );
  });

  group('plugin errors', () {
    test('a missing plugin means unavailable', () {
      expect(
        mapSegmenterError(MissingPluginException()),
        isA<SegmenterUnavailable>(),
      );
    });

    test('a model that is not downloaded means unavailable', () {
      final error = PlatformException(
        code: 'Subject segmentation failure!',
        message:
            'Waiting for the subject segmentation module to be downloaded.',
      );

      expect(mapSegmenterError(error), isA<SegmenterUnavailable>());
    });

    test('any other platform error means this photo failed', () {
      final error = PlatformException(code: 'Subject segmentation failure!');

      expect(mapSegmenterError(error), isA<CutoutFailed>());
      expect(mapSegmenterError(StateError('x')), isA<CutoutFailed>());
    });
  });
}
