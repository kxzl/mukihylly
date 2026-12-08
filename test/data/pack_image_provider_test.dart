import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/data/pack_image_provider.dart';

import '../helpers/fake_pack.dart';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('pack_provider'));
  tearDown(() => temp.deleteSync(recursive: true));

  Future<ui.Image> firstImage(ImageProvider provider) {
    final done = Completer<ui.Image>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) done.complete(info.image);
        stream.removeListener(listener);
      },
      onError: (error, _) {
        if (!done.isCompleted) done.completeError(error);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return done.future;
  }

  testWidgets('decodes the entry it names', (tester) async {
    final file = await tester.runAsync(() => writePack(temp, [1, 2]));
    await tester.runAsync(() async {
      final reader = await PackReader.open(file!);
      final image = await firstImage(PackImageProvider(reader, 'm2.webp'));

      expect(image.width, 1);
      expect(image.height, 1);
      expect(reader.bytesRead, tinyPng.length);
    });
  });

  testWidgets('a name that is not in the pack is an image error', (
    tester,
  ) async {
    final file = await tester.runAsync(() => writePack(temp, [1]));
    await tester.runAsync(() async {
      final reader = await PackReader.open(file!);

      await expectLater(
        firstImage(PackImageProvider(reader, 'nope.webp')),
        throwsA(isA<FormatException>()),
      );
    });
  });

  testWidgets('bytes that are not a picture are an image error', (
    tester,
  ) async {
    final file = File('${temp.path}/bad.mkh');
    final writer = PackWriter()..addBytes('a.webp', [1, 2, 3, 4]);
    await tester.runAsync(() => writer.writeTo(file));
    await tester.runAsync(() async {
      final reader = await PackReader.open(file);

      await expectLater(
        firstImage(PackImageProvider(reader, 'a.webp')),
        throwsA(anything),
      );
    });
  });

  testWidgets('an empty entry is an image error', (tester) async {
    final file = File('${temp.path}/empty.mkh');
    final writer = PackWriter()..addBytes('a.webp', const []);
    await tester.runAsync(() => writer.writeTo(file));
    await tester.runAsync(() async {
      final reader = await PackReader.open(file);

      await expectLater(
        firstImage(PackImageProvider(reader, 'a.webp')),
        throwsA(isA<StateError>()),
      );
    });
  });

  testWidgets('a file cut short after it was opened is an image error', (
    tester,
  ) async {
    final file = await tester.runAsync(() => writePack(temp, [1]));
    await tester.runAsync(() async {
      final reader = await PackReader.open(file!);
      final bytes = file.readAsBytesSync();
      file.writeAsBytesSync(Uint8List.sublistView(bytes, 0, bytes.length - 10));

      await expectLater(
        firstImage(PackImageProvider(reader, 'm1.webp')),
        throwsA(isA<FormatException>()),
      );
    });
  });

  testWidgets('providers for one reader and name are equal', (tester) async {
    final file = await tester.runAsync(() => writePack(temp, [1, 2]));
    final reader = await tester.runAsync(() => PackReader.open(file!));
    final other = await tester.runAsync(() => PackReader.open(file!));

    final a = PackImageProvider(reader!, 'm1.webp');
    expect(a, PackImageProvider(reader, 'm1.webp'));
    expect(a.hashCode, PackImageProvider(reader, 'm1.webp').hashCode);
    expect(a, isNot(PackImageProvider(reader, 'm2.webp')));
    expect(a, isNot(PackImageProvider(other!, 'm1.webp')));
    expect(a.toString(), contains('m1.webp'));
  });
}
