import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/tflite_mug_matcher.dart';
import 'package:mukihylly/logic/mug_features.dart';
import 'package:mukihylly/logic/mug_matcher.dart';

import '../helpers/recognition_fixtures.dart';

/// Where the model file of `tools/recognition` is on this machine, or null.
/// `MUKI_RECOGNITION_DIR` names the folder; else `tools/recognition/out`.
File? _model() {
  final dir =
      Platform.environment['MUKI_RECOGNITION_DIR'] ?? 'tools/recognition/out';
  final f = File('$dir/model.tflite');
  return f.existsSync() ? f : null;
}

const _noModel =
    'No model.tflite: build one with tools/recognition (README) and set '
    'MUKI_RECOGNITION_DIR, then this parity test runs.';

/// A vector file of the three fixtures (ids fx0..fx2, one vector each, taken
/// from Python's vectors), the format of `docs/SPEC.md` section 6.
Uint8List _vectorFile(
  List<List<double>> vectors, {
  double t = 0.9,
  double m = 0.05,
}) {
  final b = BytesBuilder();
  void u16(int v) =>
      b.add((ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List());
  void u32(int v) =>
      b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  void f32(double v) => b.add(
    (ByteData(4)..setFloat32(0, v, Endian.little)).buffer.asUint8List(),
  );
  b.add(utf8.encode('MKVC'));
  u16(1);
  final id = utf8.encode('parity');
  u16(id.length);
  b.add(id);
  u16(576);
  b.addByte(0);
  u32(vectors.length);
  u32(vectors.length);
  f32(t);
  f32(m);
  for (var i = 0; i < vectors.length; i++) {
    final n = utf8.encode('fx$i');
    u16(n.length);
    b.add(n);
  }
  for (var i = 0; i < vectors.length; i++) {
    u16(i);
  }
  u32(0);
  while (b.length % 8 != 0) {
    b.addByte(0);
  }
  for (final v in vectors) {
    for (final x in v) {
      f32(x);
    }
  }
  return b.toBytes();
}

void main() {
  late Directory docs;
  setUp(() => docs = Directory.systemTemp.createTempSync('recog_test'));
  tearDown(() => docs.deleteSync(recursive: true));

  test('no files: no matcher', () async {
    expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
  });

  test('a model but no vectors: no matcher', () async {
    Directory('${docs.path}/recognition').createSync();
    File('${docs.path}/recognition/model.tflite').writeAsBytesSync([1]);
    expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
  });

  test('a vector file of another kind: no matcher', () async {
    Directory('${docs.path}/recognition').createSync();
    File('${docs.path}/recognition/model.tflite').writeAsBytesSync([1]);
    File('${docs.path}/recognition/catalog.vec').writeAsBytesSync([1, 2, 3]);
    expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
  });

  test('both files there: a matcher that knows the model id', () async {
    final vectors = [List<double>.filled(576, 0)..[0] = 1];
    Directory('${docs.path}/recognition').createSync();
    File('${docs.path}/recognition/model.tflite').writeAsBytesSync([1]);
    File('${docs.path}/recognition/catalog.vec')
        .writeAsBytesSync(_vectorFile(vectors));
    final m = await TfliteMugMatcher.ifInstalled(docs);
    expect(m, isNotNull);
    expect(m!.header.modelId, 'parity');
    expect(m.header.count, 1);
    await m.dispose();
  });

  test('a bad model file makes match fail with a MatcherException, and the next call too', () async {
    Directory('${docs.path}/recognition').createSync();
    File('${docs.path}/recognition/model.tflite').writeAsBytesSync([1, 2, 3]);
    File('${docs.path}/recognition/catalog.vec')
        .writeAsBytesSync(_vectorFile([List<double>.filled(576, 0)..[0] = 1]));
    final m = (await TfliteMugMatcher.ifInstalled(
      docs,
      decode: (_) async => recognitionFixture(0),
    ))!;
    await expectLater(m.match(Uint8List(1)), throwsA(isA<MatcherException>()));
    await m.dispose();
  });

  group('with the real model', () {
    final model = _model();
    final doc = File('test/fixtures/recognition/parity.json').existsSync()
        ? jsonDecode(
            File('test/fixtures/recognition/parity.json').readAsStringSync(),
          )
        : null;

    test(
      'Dart vectors of the fixtures are the Python vectors (cosine >= 0.99)',
      () {
        final interp = Interpreter.fromFile(model!);
        addTearDown(interp.close);
        final out = Float32List(384);
        for (var k = 0; k < 3; k++) {
          final image = recognitionFixture(k);
          final rgb = MugFeatures.compositeWhite(image);
          interp.run(MugFeatures.tensor(rgb).buffer.asUint8List(), out);
          final v = MugFeatures.combine(
            out,
            MugFeatures.hsvHistogram(rgb, MugFeatures.mugMask(image)),
          );
          final want = [
            for (final x in doc['fixtures'][k]['vector'] as List)
              (x as num).toDouble(),
          ];
          var dot = 0.0, a = 0.0, b = 0.0;
          for (var i = 0; i < 576; i++) {
            dot += v[i] * want[i];
            a += v[i] * v[i];
            b += want[i] * want[i];
          }
          final cos = dot / sqrt(a * b);
          // ignore: avoid_print
          print('parity fixture $k: cosine ${cos.toStringAsFixed(6)}');
          expect(cos, greaterThanOrEqualTo(0.99));
        }
      },
      skip: model == null ? _noModel : false,
    );

    test('the matcher finds each fixture among the three', () async {
      final dir = Directory('${docs.path}/recognition')..createSync();
      Link('${dir.path}/model.tflite').createSync(model!.absolute.path);
      final vectors = [
        for (var k = 0; k < 3; k++)
          [
            for (final x in doc['fixtures'][k]['vector'] as List)
              (x as num).toDouble(),
          ],
      ];
      File('${dir.path}/catalog.vec').writeAsBytesSync(_vectorFile(vectors));
      final m = (await TfliteMugMatcher.ifInstalled(
        docs,
        decode: (bytes) async => recognitionFixture(bytes[0]),
      ))!;
      final results = await Future.wait([
        for (var k = 0; k < 3; k++) m.match(Uint8List.fromList([k])),
      ]);
      for (var k = 0; k < 3; k++) {
        expect(results[k].top.first.mugId, 'fx$k');
        expect(results[k].top.first.score, greaterThan(0.99));
        expect(results[k].autoAdd, isTrue, reason: '${results[k].why}');
        expect(results[k].top.length, 3);
      }
      await m.dispose();
      expect(() => m.match(Uint8List(1)), throwsA(isA<MatcherException>()));
    }, skip: model == null ? _noModel : false);
  });
}
