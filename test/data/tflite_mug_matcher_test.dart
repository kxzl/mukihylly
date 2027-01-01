import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter_litert/flutter_litert.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/personal_refs.dart';
import 'package:mukihylly/data/photo_decode.dart';
import 'package:mukihylly/data/tflite_mug_matcher.dart';
import 'package:mukihylly/logic/mug_features.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/rgba_image.dart';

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
    'MUKI_RECOGNITION_DIR, then this test runs.';

/// A vector file (version 2) of 576-d vectors, ids fx0, fx1, ...: the format of
/// `docs/SPEC.md` section 6.
Uint8List _vectorFile(
  List<List<double>> vectors, {
  double t = 0.9,
  double m = 0.05,
  int modelBytes = 1,
  List<int>? sha8,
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
  u16(2);
  final id = utf8.encode('parity');
  u16(id.length);
  b.add(id);
  u32(modelBytes);
  b.add(sha8 ?? List.filled(8, 0));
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

List<double> _unit(int i) => List<double>.filled(576, 0)..[i] = 1;

/// Puts a model of [model] bytes and vectors into `<docs>/recognition`.
void _install(
  Directory docs, {
  Uint8List? model,
  Uint8List? vectors,
  List<double>? one,
}) {
  final dir = Directory('${docs.path}/recognition')..createSync();
  final m = model ?? Uint8List.fromList([1, 2, 3]);
  File('${dir.path}/model.tflite').writeAsBytesSync(m);
  File('${dir.path}/catalog.vec').writeAsBytesSync(
    vectors ??
        _vectorFile(
          [one ?? _unit(0)],
          modelBytes: m.length,
          sha8: sha256.convert(m).bytes.sublist(0, 8),
        ),
  );
}

/// A worker that counts what is asked of it.
class _FakeWorker implements MatcherWorker {
  _FakeWorker(this.log, this.n, {this.keepLoaded = false});
  final List<String> log;
  final int n;
  @override
  final bool keepLoaded;
  Completer<void>? hold;

  @override
  Future<MatchResult> match(Uint8List pixels) async {
    log.add('match $n');
    await hold?.future;
    return const MatchResult(top: [MatchCandidate('fx0', 0.99)], autoAdd: true);
  }

  @override
  Future<void> stop() async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    log.add('stop $n');
  }
}

/// A runner that records its runs; [fail] makes the next run throw.
class _Runner implements ModelRunner {
  _Runner(this.name, this.log, {this.isGpu = false, this.fail = false});
  final String name;
  final List<String> log;
  @override
  final bool isGpu;
  bool fail;

  @override
  Float32List run(Float32List input) {
    log.add('$name run');
    if (fail) throw StateError('GPU context lost');
    return Float32List.fromList([isGpu ? 1 : 2]);
  }

  @override
  void close() => log.add('$name close');
}

void main() {
  late Directory docs;
  setUp(() => docs = Directory.systemTemp.createTempSync('recog_test'));
  tearDown(() => docs.deleteSync(recursive: true));

  Future<RgbaImage> fixtureDecoder(Uint8List b) async =>
      recognitionFixture(b[0]);

  group('what is installed', () {
    test('no files: no matcher', () async {
      expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
    });

    test('a model but no vectors: no matcher', () async {
      Directory('${docs.path}/recognition').createSync();
      File('${docs.path}/recognition/model.tflite').writeAsBytesSync([1]);
      expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
    });

    test('a vector file of another kind: no matcher', () async {
      _install(docs, vectors: Uint8List.fromList([1, 2, 3]));
      expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
    });

    test(
      'both files there and matching: a matcher that knows the model id',
      () async {
        _install(docs);
        final m = await TfliteMugMatcher.ifInstalled(docs);
        expect(m, isNotNull);
        expect(m!.header.modelId, 'parity');
        expect(m.header.count, 1);
        expect(m.loaded, isFalse, reason: 'the model loads at the first match');
        await m.dispose();
      },
    );

    test('a vector file that is cut off is not installed', () async {
      final whole = _vectorFile([_unit(0)], modelBytes: 3);
      _install(docs, vectors: whole.sublist(0, whole.length - 100));
      expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
    });

    test(
      'a model of another size than the vectors name is not installed',
      () async {
        _install(docs, vectors: _vectorFile([_unit(0)], modelBytes: 999));
        expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
        _install(
          docs,
          model: Uint8List(0),
          vectors: _vectorFile([_unit(0)], modelBytes: 0),
        );
        expect(await TfliteMugMatcher.ifInstalled(docs), isNull);
      },
    );
  });

  group('a GPU that fails after its check', () {
    test('the run goes to a new CPU runner, which stays', () {
      final log = <String>[];
      final gpu = _Runner('gpu', log, isGpu: true);
      final r = FallbackRunner(gpu, () => _Runner('cpu', log));
      expect(r.run(Float32List(1)).first, 1);
      gpu.fail = true;
      expect(r.run(Float32List(1)).first, 2);
      expect(r.isGpu, isFalse);
      expect(r.run(Float32List(1)).first, 2);
      expect(log, ['gpu run', 'gpu run', 'gpu close', 'cpu run', 'cpu run']);
    });

    test('a CPU failure is reported, not retried', () {
      final log = <String>[];
      final r = FallbackRunner(_Runner('cpu', log, fail: true), () {
        log.add('new cpu');
        return _Runner('cpu2', log);
      });
      expect(() => r.run(Float32List(1)), throwsStateError);
      expect(log, ['cpu run']);
    });
  });

  group('the user\'s own references', () {
    Float32List look(double x) =>
        Float32List(MugFeatures.dims)..fillRange(0, MugFeatures.dims, x);

    Future<(TfliteMugMatcher, Uint8List)> make() async {
      _install(docs);
      final m = (await TfliteMugMatcher.ifInstalled(docs))!;
      return (m, m.header.modelSha8);
    }

    PersonalRefs? read(Uint8List sha) {
      final f = PersonalRefs.fileIn(docs.path);
      if (!f.existsSync()) return null;
      return PersonalRefs.parse(
        f.readAsBytesSync(),
        sha8: sha,
        dims: MugFeatures.dims,
      );
    }

    test('an Undo puts back the reference the add pushed out', () async {
      final (m, sha) = await make();
      for (final x in [0.1, 0.2, 0.3]) {
        await m.learn('m-19', look(x));
      }
      // The same object for both, as the scan screen gives it.
      final fourth = look(0.4);
      await m.learn('m-19', fourth);
      await m.unlearn('m-19', fourth);
      expect(
        [for (final (_, v) in read(sha)!.entries) v],
        [look(0.1), look(0.2), look(0.3)],
      );
    });

    test('a pushed-out reference never moves to another mug', () async {
      final (m, sha) = await make();
      for (final x in [0.1, 0.2, 0.3]) {
        await m.learn('m-19', look(x));
      }
      // Added as one mug, undone, picked as another from the list (the same
      // look), and undone again.
      final seen = look(0.4);
      await m.learn('m-19', seen);
      await m.unlearn('m-19', seen);
      await m.learn('m-17', seen);
      await m.unlearn('m-17', seen);
      expect(
        [for (final (id, _) in read(sha)!.entries) id],
        ['m-19', 'm-19', 'm-19'],
      );
    });

    test(
      'learn keeps the look in the documents folder, unlearn drops it',
      () async {
        final (m, sha) = await make();
        await m.learn('m-19', look(0.1));
        await m.learn('m-17', look(0.2));
        expect(read(sha)!.entries.map((e) => e.$1), ['m-19', 'm-17']);
        await m.unlearn('m-19', look(0.1));
        expect(read(sha)!.entries.map((e) => e.$1), ['m-17']);
        expect(
          File('${docs.path}/recognition/${PersonalRefs.fileName}')
              .existsSync(),
          isFalse,
          reason: 'not where "Remove quick scan data" deletes',
        );
        await m.dispose();
      },
    );

    test(
      'references of an older model are dropped at the next learn',
      () async {
        final (m, sha) = await make();
        final old = Uint8List.fromList([9, 9, 9, 9, 9, 9, 9, 9]);
        PersonalRefs.fileIn(docs.path).writeAsBytesSync(
          PersonalRefs.empty(
            old,
            MugFeatures.dims,
          ).add('m-1', look(1)).encode(),
        );
        await m.learn('m-19', look(0.1));
        expect(read(sha)!.entries.map((e) => e.$1), ['m-19']);
        await m.dispose();
      },
    );

    test('forget gives back what it dropped, and learning it again restores '
        'the file', () async {
      final (m, sha) = await make();
      await m.learn('m-19', look(0.1));
      await m.learn('m-19', look(-0.1));
      final gone = await m.forget('m-19', look(0.1));
      expect(gone, look(0.1));
      expect(read(sha)!.entries.single.$2, look(-0.1));
      await m.learn('m-19', gone!);
      expect(read(sha)!.entries.map((e) => e.$2), [look(-0.1), look(0.1)]);
      expect(await m.forget('m-17', look(0.1)), isNull);
      await m.dispose();
    });

    test('forget gives nothing back when the file is not written', () async {
      final (m, sha) = await make();
      await m.learn('m-19', look(0.1));
      // A folder where the new file would be written.
      Directory('${PersonalRefs.fileIn(docs.path).path}.tmp').createSync();
      expect(await m.forget('m-19', look(0.1)), isNull);
      expect(read(sha)!.entries, hasLength(1));
      await m.dispose();
    });

    test('learning never throws, even when the folder is gone', () async {
      final (m, _) = await make();
      docs.deleteSync(recursive: true);
      await m.learn('m-19', look(0.1));
      docs.createSync();
      await m.dispose();
    });
  });

  group('the matcher around a worker', () {
    Future<(TfliteMugMatcher, List<String>, List<Object>)> make({
      Duration idle = const Duration(milliseconds: 80),
      int failStarts = 0,
      bool gpu = false,
    }) async {
      _install(docs);
      final log = <String>[];
      final workers = <Object>[];
      var starts = 0;
      final m = (await TfliteMugMatcher.ifInstalled(
        docs,
        decode: fixtureDecoder,
        idleTimeout: idle,
        startWorker: (model, vectors, header) async {
          starts++;
          log.add('start $starts');
          if (starts <= failStarts) throw const MatcherException('no start');
          final w = _FakeWorker(log, starts, keepLoaded: gpu);
          workers.add(w);
          return w;
        },
      ))!;
      return (m, log, workers);
    }

    test('a failed start is not kept: the next call starts again', () async {
      final (m, log, _) = await make(failStarts: 1);
      await expectLater(
        m.match(Uint8List.fromList([0])),
        throwsA(isA<MatcherException>()),
      );
      final r = await m.match(Uint8List.fromList([0]));
      expect(r.top.first.mugId, 'fx0');
      expect(log, ['start 1', 'start 2', 'match 2']);
      await m.dispose();
    });

    test('a worker on the GPU stays loaded when idle: one GPU environment '
        'per app run', () async {
      final (m, log, _) = await make(gpu: true);
      await m.match(Uint8List.fromList([0]));
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(m.loaded, isTrue);
      expect(log, ['start 1', 'match 1']);
      await m.dispose();
      expect(log.last, 'stop 1');
    });

    test(
      'the model unloads after the idle time and loads again at the next match',
      () async {
        final (m, log, _) = await make();
        await m.match(Uint8List.fromList([0]));
        expect(m.loaded, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 250));
        expect(m.loaded, isFalse);
        expect(log, ['start 1', 'match 1', 'stop 1']);
        await m.match(Uint8List.fromList([0]));
        expect(log.sublist(3), ['start 2', 'match 2']);
        await m.dispose();
        expect(log.last, 'stop 2');
      },
    );

    test('a match in progress keeps the model loaded; the idle time counts from its end', () async {
      final (m, log, workers) = await make(
        idle: const Duration(milliseconds: 80),
      );
      await m.match(Uint8List.fromList([0]));
      (workers.single as _FakeWorker).hold = Completer<void>();
      final slow = m.match(Uint8List.fromList([0]));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(log, isNot(contains('stop 1')), reason: 'busy, not idle');
      (workers.single as _FakeWorker).hold!.complete();
      await slow;
      expect(m.loaded, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(log, contains('stop 1'));
      await m.dispose();
    });

    test(
      'dispose waits for queued matches and for the model to be freed',
      () async {
        final (m, log, _) = await make(idle: const Duration(minutes: 1));
        final a = m.match(Uint8List.fromList([0]));
        final b = m.match(Uint8List.fromList([1]));
        await m.dispose();
        expect((await a).autoAdd, isTrue);
        expect((await b).autoAdd, isTrue);
        expect(log, ['start 1', 'match 1', 'match 1', 'stop 1']);
      },
    );

    test(
      'after dispose, match fails in the returned future, not at the call',
      () async {
        final (m, _, _) = await make();
        await m.dispose();
        late Future<MatchResult> f;
        expect(() => f = m.match(Uint8List(1)), returnsNormally);
        await expectLater(f, throwsA(isA<MatcherException>()));
      },
    );

    test(
      'warm-up loads the model, so the first look does not start it',
      () async {
        final (m, log, _) = await make(idle: const Duration(minutes: 1));
        await m.warmUp();
        expect(m.loaded, isTrue);
        expect(log, ['start 1']);
        await m.match(Uint8List.fromList([0]));
        expect(log, ['start 1', 'match 1']);
        await m.dispose();
      },
    );

    test('warm-up never throws when the model cannot start', () async {
      final (m, log, _) = await make(failStarts: 1);
      await m.warmUp();
      expect(m.loaded, isFalse);
      expect((await m.match(Uint8List.fromList([0]))).top, isNotEmpty);
      expect(log, ['start 1', 'start 2', 'match 2']);
      await m.dispose();
    });

    test('pixels go to the worker without a decode', () async {
      _install(docs);
      var decodes = 0;
      final log = <String>[];
      final m = (await TfliteMugMatcher.ifInstalled(
        docs,
        decode: (_) async {
          decodes++;
          return RgbaImage.blank(512, 512);
        },
        startWorker: (a, b, c) async => _FakeWorker(log, 1),
      ))!;
      final r = await m.matchPixels(RgbaImage.blank(512, 512));
      expect(r.top.first.mugId, 'fx0');
      expect(decodes, 0);
      await expectLater(
        m.matchPixels(RgbaImage.blank(8, 8)),
        throwsA(isA<MatcherException>()),
      );
      await m.dispose();
    });

    test('a cut-out that is not 512x512 is refused', () async {
      _install(docs);
      final m = (await TfliteMugMatcher.ifInstalled(
        docs,
        decode: (_) async => RgbaImage.blank(8, 8),
        startWorker: (a, b, c) async => _FakeWorker([], 1),
      ))!;
      await expectLater(
        m.match(Uint8List(1)),
        throwsA(isA<MatcherException>()),
      );
      await m.dispose();
    });
  });

  group('the real decoder', () {
    testWidgets('PNG bytes decode to the fixture pixels (straight alpha)', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final fx = recognitionFixture(1);
        final completer = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          fx.pixels,
          512,
          512,
          ui.PixelFormat.rgba8888,
          completer.complete,
        );
        final image = await completer.future;
        final png = await toPng(image);
        final back = await decodeToRgba(png);
        expect(back.width, 512);
        var worst = 0;
        for (var i = 0; i < 512 * 512; i++) {
          if (fx.pixels[i * 4 + 3] < 230) continue;
          for (var c = 0; c < 3; c++) {
            worst = max(
              worst,
              (fx.pixels[i * 4 + c] - back.pixels[i * 4 + c]).abs(),
            );
          }
        }
        expect(worst, lessThanOrEqualTo(2));
      });
    });
  });

  group('with the real model', () {
    final model = _model();
    final doc = File('test/fixtures/recognition/parity.json').existsSync()
        ? jsonDecode(
            File('test/fixtures/recognition/parity.json').readAsStringSync(),
          )
        : null;
    List<double> want(int k) => [
      for (final x in doc['fixtures'][k]['vector'] as List)
        (x as num).toDouble(),
    ];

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
          final w = want(k);
          var dot = 0.0, a = 0.0, b = 0.0;
          for (var i = 0; i < 576; i++) {
            dot += v[i] * w[i];
            a += v[i] * v[i];
            b += w[i] * w[i];
          }
          final cos = dot / sqrt(a * b);
          // ignore: avoid_print
          print('parity fixture $k: cosine ${cos.toStringAsFixed(6)}');
          expect(
            cos,
            greaterThanOrEqualTo(0.99),
            reason: 'parity.json is for model ${doc['model_id']}',
          );
        }
      },
      skip: model == null ? _noModel : false,
    );

    Directory install(Directory docs, {List<int>? shaOverride}) {
      final dir = Directory('${docs.path}/recognition')..createSync();
      final bytes = model!.readAsBytesSync();
      File('${dir.path}/model.tflite').writeAsBytesSync(bytes);
      File('${dir.path}/catalog.vec').writeAsBytesSync(
        _vectorFile(
          [for (var k = 0; k < 3; k++) want(k)],
          modelBytes: bytes.length,
          sha8: shaOverride ?? sha256.convert(bytes).bytes.sublist(0, 8),
        ),
      );
      return dir;
    }

    test(
      'the matcher finds each fixture among the three, also with noise',
      () async {
        install(docs);
        final m = (await TfliteMugMatcher.ifInstalled(
          docs,
          decode: fixtureDecoder,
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

        // A picture that is not the reference: noise of up to 12 levels on every pixel.
        final noisy = (await TfliteMugMatcher.ifInstalled(
          docs,
          decode: (b) async {
            final img = recognitionFixture(b[0]);
            final rnd = Random(7);
            final px = Uint8List.fromList(img.pixels);
            for (var i = 0; i < px.length; i++) {
              if (i % 4 == 3) continue;
              px[i] = (px[i] + rnd.nextInt(25) - 12).clamp(0, 255);
            }
            return RgbaImage(512, 512, px);
          },
        ))!;
        for (var k = 0; k < 3; k++) {
          final r = await noisy.match(Uint8List.fromList([k]));
          expect(r.top.first.mugId, 'fx$k');
          expect(r.top.first.score, lessThan(0.9999));
          expect(r.top.first.score, greaterThan(0.6));
        }
        await noisy.dispose();
      },
      skip: model == null ? _noModel : false,
    );

    test('a learnt look lifts its mug from the next match on, and Undo takes '
        'it back', () async {
      install(docs);
      final m = (await TfliteMugMatcher.ifInstalled(
        docs,
        decode: (b) async {
          final img = recognitionFixture(b[0]);
          final rnd = Random(3);
          final px = Uint8List.fromList(img.pixels);
          for (var i = 0; i < px.length; i++) {
            if (i % 4 == 3) continue;
            px[i] = (px[i] + rnd.nextInt(25) - 12).clamp(0, 255);
          }
          return RgbaImage(512, 512, px);
        },
      ))!;
      final first = await m.match(Uint8List.fromList([0]));
      expect(first.top.first.mugId, 'fx0');
      expect(first.vector, hasLength(MugFeatures.dims));
      // The user says this look is fx2.
      await m.learn('fx2', first.vector!);
      final again = await m.match(Uint8List.fromList([0]));
      expect(again.top.first.mugId, 'fx2');
      expect(again.top.first.personal, isTrue);
      expect(again.top.first.score, closeTo(1, 1e-4));
      expect(again.autoAdd, isFalse);
      await m.unlearn('fx2', first.vector!);
      final undone = await m.match(Uint8List.fromList([0]));
      expect(undone.top.first.mugId, 'fx0');
      expect(undone.top.first.personal, isFalse);
      await m.dispose();
    }, skip: model == null ? _noModel : false);

    test('a model that is not the one the vectors were made with is refused when it loads', () async {
      install(docs, shaOverride: List.filled(8, 7));
      final m = (await TfliteMugMatcher.ifInstalled(
        docs,
        decode: fixtureDecoder,
      ))!;
      await expectLater(
        m.match(Uint8List.fromList([0])),
        throwsA(
          isA<MatcherException>().having(
            (e) => e.message,
            'message',
            contains('not the file'),
          ),
        ),
      );
      expect(m.loaded, isFalse);
      await m.dispose();
    }, skip: model == null ? _noModel : false);

    test(
      'a bad model file makes match fail with a MatcherException, twice',
      () async {
        _install(docs, model: Uint8List.fromList(List.filled(64, 3)));
        final m = (await TfliteMugMatcher.ifInstalled(
          docs,
          decode: fixtureDecoder,
        ))!;
        await expectLater(
          m.match(Uint8List(1)),
          throwsA(isA<MatcherException>()),
        );
        await expectLater(
          m.match(Uint8List(1)),
          throwsA(isA<MatcherException>()),
        );
        await m.dispose();
      },
    );
  });
}
