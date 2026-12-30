import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/widgets/picture_rings.dart';

import '../../helpers/fake_pack.dart';

/// A picture that is ready at once, one of many.
class _Picture extends ImageProvider<_Picture> {
  _Picture(this.image);

  final ui.Image image;

  @override
  Future<_Picture> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Picture key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        SynchronousFuture(ImageInfo(image: image.clone())),
      );
}

/// Shows the outline of [image] in a new widget. True when it was known at
/// once, from an earlier time.
Future<bool> _known(WidgetTester tester, ImageProvider image) async {
  bool? first;
  await tester.pumpWidget(
    PictureRingsBuilder(
      key: UniqueKey(),
      image: image,
      builder: (context, rings, {required failed}) {
        first ??= rings != null;
        return const SizedBox();
      },
    ),
  );
  return first!;
}

/// Shows [image] until its outline has been read.
Future<void> _read(WidgetTester tester, ImageProvider image) async {
  PictureRings? found;
  await tester.pumpWidget(
    PictureRingsBuilder(
      key: UniqueKey(),
      image: image,
      builder: (context, rings, {required failed}) {
        found = rings;
        return const SizedBox();
      },
    ),
  );
  for (var i = 0; found == null && i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1)),
    );
    // A read waits until nothing has been drawn for a moment.
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(found, isNotNull, reason: 'the outline was not read');
}

void main() {
  testWidgets('the outline used longest ago is the one that goes', (
    tester,
  ) async {
    final image = (await tester.runAsync(
      () => createTestImage(width: 4, height: 4),
    ))!;
    final pictures = [for (var i = 0; i <= 300; i++) _Picture(image)];
    for (final picture in pictures.take(300)) {
      await _read(tester, picture);
    }
    // The oldest is looked at again, then one more than fits is read.
    expect(await _known(tester, pictures[0]), isTrue);
    await _read(tester, pictures[300]);

    expect(await _known(tester, pictures[0]), isTrue);
    expect(await _known(tester, pictures[2]), isTrue);
    expect(await _known(tester, pictures[299]), isTrue);
    expect(await _known(tester, pictures[300]), isTrue);
    expect(await _known(tester, pictures[1]), isFalse);
  });

  testWidgets('a picture held in memory is not kept for its outline', (
    tester,
  ) async {
    final picture = MemoryImage(tinyPng);
    await _read(tester, picture);
    expect(await _known(tester, picture), isFalse);
  });
}
