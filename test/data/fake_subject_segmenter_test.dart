import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/fake_subject_segmenter.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';

File _png(Directory dir, String name, RgbaImage image) =>
    File('${dir.path}/$name')..writeAsBytesSync(encodePng(image));

RgbaImage _filled(int w, int h, List<int> rgba) {
  final image = RgbaImage.blank(w, h);
  for (var i = 0; i < image.pixels.length; i += 4) {
    image.pixels.setRange(i, i + 4, rgba);
  }
  return image;
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('fakeseg'));
  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('a white background is removed, the mug stays', (tester) async {
    final image = _filled(40, 40, const [255, 255, 255, 255]);
    for (var y = 10; y < 30; y++) {
      for (var x = 10; x < 30; x++) {
        image.pixels.setRange((y * 40 + x) * 4, (y * 40 + x) * 4 + 4, const [
          20,
          40,
          120,
          255,
        ]);
      }
    }
    final cut = await tester.runAsync(
      () => const FakeSubjectSegmenter().cut(_png(dir, 'a.png', image)),
    );
    expect(cut!.image.alphaAt(0, 0), 0);
    expect(cut.image.alphaAt(20, 20), 255);
  });

  testWidgets('a photo with no white border gets an oval in the middle', (
    tester,
  ) async {
    final image = _filled(40, 40, const [90, 140, 60, 255]);
    final cut = await tester.runAsync(
      () => const FakeSubjectSegmenter().cut(_png(dir, 'b.png', image)),
    );
    expect(cut!.image.alphaAt(1, 1), 0);
    expect(cut.image.alphaAt(20, 20), 255);
  });

  testWidgets('a cut-out that already has transparency is kept', (
    tester,
  ) async {
    final image = _filled(20, 20, const [10, 20, 30, 255]);
    image.pixels[3] = 0;
    final cut = await tester.runAsync(
      () => const FakeSubjectSegmenter().cut(_png(dir, 'c.png', image)),
    );
    expect(cut!.image.alphaAt(0, 0), 0);
    expect(cut.image.alphaAt(10, 10), 255);
  });
}
