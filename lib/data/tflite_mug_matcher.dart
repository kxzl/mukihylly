import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../logic/mug_features.dart';
import '../logic/mug_index.dart';
import '../logic/mug_matcher.dart';
import '../logic/rgba_image.dart';
import 'personal_refs.dart';
import 'photo_decode.dart';
import 'photo_store.dart';
import 'vector_file.dart';

/// Decodes the bytes of a cut-out to pixels.
typedef CutoutDecoder = Future<RgbaImage> Function(Uint8List bytes);

/// The part of the matcher that holds the model: starts once, answers one
/// request at a time, stops. The real one is an isolate; tests give a fake.
abstract class MatcherWorker {
  Future<MatchResult> match(Uint8List pixels);

  /// Frees the model. Completes when it is freed.
  Future<void> stop();

  /// True when the worker runs on the GPU. It then stays loaded when idle:
  /// LiteRT keeps one GPU environment per isolate and never frees it, so a
  /// new isolate per scan would leak one each time (review of #157).
  bool get keepLoaded;
}

/// Starts a [MatcherWorker] for these files. Tests pass their own.
typedef WorkerStarter = Future<MatcherWorker> Function(
  File model,
  File vectors,
  VectorHeader header,
);

/// The on-device mug recogniser (`docs/SPEC.md`, section 4, Quick scan): the
/// DINOv2-small TFLite model and the catalog vectors, both from
/// `<documents>/recognition/` (put there by `tools/recognition`, never in the
/// APK), run in one long-lived isolate.
///
/// Start-up only looks at the files: both are there, the model has the size the
/// vector file names, the vector file is whole. The model and the vectors are
/// loaded by the first [match] (and checked against the SHA-256 the vector
/// file names), and unloaded again after [idleTimeout] with no match, so a phone
/// that scans once pays nothing afterwards. One match at a time: calls queue.
class TfliteMugMatcher implements PixelMugMatcher, LearningMatcher {
  TfliteMugMatcher._(
    this._model,
    this._vectors,
    this.header,
    this._decode,
    this.idleTimeout,
    this._start,
  );

  /// The folder name inside the documents folder.
  static const String folder = 'recognition';
  static const String modelFile = 'model.tflite';
  static const String vectorsFile = 'catalog.vec';

  /// How long the model stays loaded after the last match.
  static const Duration defaultIdleTimeout = Duration(seconds: 60);

  /// The matcher for the files in `<[documents]>/recognition/`, or null when
  /// either is missing, the model is not the file the vectors were made with
  /// (by size), or the vector file is cut off or not one this app reads. Never
  /// throws. Reads the start of the vector file and the sizes of both.
  static Future<TfliteMugMatcher?> ifInstalled(
    Directory documents, {
    CutoutDecoder decode = decodeToRgba,
    Duration idleTimeout = defaultIdleTimeout,
    WorkerStarter? startWorker,
  }) async {
    try {
      final model = File('${documents.path}/$folder/$modelFile');
      final vectors = File('${documents.path}/$folder/$vectorsFile');
      if (!await model.exists() || !await vectors.exists()) return null;
      final raf = await vectors.open();
      final Uint8List head;
      try {
        head = await raf.read(512);
      } finally {
        await raf.close();
      }
      final header = VectorFile.parseHeader(head);
      if (await vectors.length() < header.minFileBytes) {
        throw const MatcherException('The vector file is cut off.');
      }
      final size = await model.length();
      if (size == 0 || size != header.modelBytes) {
        throw MatcherException(
          'The model is $size bytes, the vectors were made with '
          '${header.modelBytes}.',
        );
      }
      debugPrint(
        'recognition: installed ${header.modelId}, ${header.count} vectors '
        'of ${header.dims}, ${header.idCount} mugs, '
        'T ${header.threshold.toStringAsFixed(3)}, '
        'M ${header.margin.toStringAsFixed(3)}',
      );
      return TfliteMugMatcher._(
        model,
        vectors,
        header,
        decode,
        idleTimeout,
        startWorker ?? _IsolateWorker.start,
      );
    } catch (e) {
      debugPrint('recognition: not installed ($e)');
      return null;
    }
  }

  final File _model;
  final File _vectors;
  final CutoutDecoder _decode;
  final WorkerStarter _start;

  /// How long the model stays loaded after the last match.
  final Duration idleTimeout;

  /// The start of the vector file, read at start-up.
  final VectorHeader header;

  Future<MatcherWorker>? _worker;
  MatcherWorker? _ready;
  Future<void> _queue = Future.value();
  Timer? _idle;
  int _waiting = 0;
  bool _disposed = false;

  /// True while the model is loaded or loading.
  bool get loaded => _worker != null;

  /// Loads the model (the isolate runs it once on a blank input, so XNNPACK
  /// sets itself up too), so the first real look is not the slow one. The
  /// idle time counts from here. Never throws.
  Future<void> warmUp() async {
    try {
      await _enqueue(() async {
        await _load();
        return const MatchResult(top: [], autoAdd: false);
      });
    } catch (_) {
      // The first real match reports any problem.
    }
  }

  @override
  Future<MatchResult> match(Uint8List cutout) => _enqueue(() async {
    final RgbaImage image;
    try {
      image = await _decode(cutout);
    } catch (e) {
      throw MatcherException('The cut-out cannot be read ($e).');
    }
    return _matchNow(image);
  });

  @override
  Future<MatchResult> matchPixels(RgbaImage image) =>
      _enqueue(() => _matchNow(image));

  Future<MatchResult> _enqueue(Future<MatchResult> Function() job) {
    if (_disposed) {
      return Future.error(const MatcherException('The matcher is disposed.'));
    }
    _idle?.cancel();
    _waiting++;
    final done = _queue.then((_) => job());
    // The next call waits for this one, whatever its outcome.
    _queue = done.then((_) {}, onError: (_) {});
    _queue.whenComplete(() {
      _waiting--;
      if (_waiting == 0 && !_disposed) _idle = Timer(idleTimeout, _unload);
    });
    return done;
  }

  /// The loaded worker, started if need be. A failed start is not kept: the
  /// next call tries again (the files may have been put right meanwhile).
  Future<(MatcherWorker, Future<MatcherWorker>)> _load() async {
    final starting = _worker ??= _start(_model, _vectors, header);
    try {
      final w = await starting;
      if (identical(_worker, starting)) _ready = w;
      return (w, starting);
    } catch (_) {
      if (identical(_worker, starting)) _worker = null;
      rethrow;
    }
  }

  Future<MatchResult> _matchNow(RgbaImage image) async {
    if (image.width != MugFeatures.size || image.height != MugFeatures.size) {
      throw MatcherException(
        'The cut-out is ${image.width}x${image.height}, not 512x512.',
      );
    }
    final (worker, starting) = await _load();
    try {
      return await worker.match(image.pixels);
    } on MatcherException {
      // A worker that died or timed out is dropped; the next call starts a
      // new one.
      if (identical(_worker, starting)) {
        _worker = null;
        unawaited(worker.stop().catchError((_) {}));
      }
      rethrow;
    }
  }

  /// Frees the model after [idleTimeout] with nothing to do.
  void _unload() {
    if (_waiting > 0 || _disposed) return;
    if (_ready?.keepLoaded ?? false) return;
    final w = _worker;
    _worker = null;
    _ready = null;
    if (w != null) unawaited(w.then((x) => x.stop()).catchError((_) {}));
  }

  /// The user's own references, in the documents folder.
  File get _refsFile => PersonalRefs.fileIn(_vectors.parent.parent.path);

  Future<void> _refsLock = Future.value();

  /// Changes the references file one change at a time: read, [change], write
  /// to a temp file and rename it into place. Never throws.
  /// True when the changed file was written.
  Future<bool> _changeRefs(PersonalRefs Function(PersonalRefs) change) {
    // Under a lock of the photo folder, so a restore never moves the file
    // between the read and the write.
    final photos = PhotoStore(_vectors.parent.parent);
    Future<bool> write() async {
      try {
        final file = _refsFile;
        final dims = MugFeatures.dims;
        final old = await file.exists()
            ? PersonalRefs.parse(
                await file.readAsBytes(),
                sha8: header.modelSha8,
                dims: dims,
              )
            : null;
        final next = change(old ?? PersonalRefs.empty(header.modelSha8, dims));
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsBytes(next.encode(), flush: true);
        await tmp.rename(file.path);
        return true;
      } catch (e) {
        debugPrint('recognition: own reference not saved ($e)');
        return false;
      }
    }

    final job = _refsLock.then((_) => photos.locked('.refs', write));
    _refsLock = job;
    return job;
  }

  /// The reference that learning a vector pushed out, for its Undo. Static:
  /// a reload may put a new matcher in place between the two.
  static final Expando<Float32List> _pushedOut = Expando('reference');

  @override
  Future<void> learn(String mugId, Float32List vector) => _changeRefs((r) {
    final next = r.add(mugId, vector);
    // The same look can be learned again, for another mug, after an Undo.
    _pushedOut[vector] = null;
    for (final e in r.entries) {
      if (!next.entries.contains(e)) _pushedOut[vector] = e.$2;
    }
    return next;
  });

  @override
  Future<void> unlearn(String mugId, Float32List vector) =>
      _changeRefs((r) => r.remove(mugId, vector, restore: _pushedOut[vector]));

  @override
  Future<Float32List?> forget(String mugId, Float32List look) async {
    Float32List? gone;
    final written = await _changeRefs((r) {
      final next = r.removeNearest(mugId, look);
      if (!identical(next, r)) {
        gone = r.entries.firstWhere((e) => !next.entries.contains(e)).$2;
      }
      return next;
    });
    return written ? gone : null;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _idle?.cancel();
    try {
      await _queue;
      final w = _worker;
      _worker = null;
      if (w != null) await (await w).stop();
    } catch (_) {
      // The worker never started: nothing to stop.
    }
  }
}

/// Runs the model on one input tensor.
@visibleForTesting
abstract class ModelRunner {
  Float32List run(Float32List input);
  void close();

  /// True for the GPU runner, which may fail after its check passed.
  bool get isGpu;
}

/// Runs on the GPU and, when a GPU run throws (a driver that ties its context
/// to one thread, or a lost context), closes it, builds the CPU runner and
/// runs that from then on (review of #157: every look failed until reload).
@visibleForTesting
class FallbackRunner implements ModelRunner {
  FallbackRunner(this._current, this._cpu);

  ModelRunner _current;
  final ModelRunner Function() _cpu;

  @override
  bool get isGpu => _current.isGpu;

  @override
  Float32List run(Float32List input) {
    try {
      return _current.run(input);
    } catch (e) {
      if (!_current.isGpu) rethrow;
      debugPrint('recognition: GPU run failed ($e), back to the CPU');
      try {
        _current.close();
      } catch (_) {}
      _current = _cpu();
      return _current.run(input);
    }
  }

  @override
  void close() => _current.close();
}

class _CpuRunner implements ModelRunner {
  @override
  bool get isGpu => false;

  _CpuRunner(this._interpreter);

  final Interpreter _interpreter;
  final Uint8List _in = Uint8List(3 * MugFeatures.net * MugFeatures.net * 4);
  final Float32List _out = Float32List(MugFeatures.clsDims);

  @override
  Float32List run(Float32List input) {
    _in.buffer.asFloat32List().setAll(0, input);
    _interpreter.run(_in, _out);
    return _out;
  }

  @override
  void close() => _interpreter.close();
}

class _GpuRunner implements ModelRunner {
  _GpuRunner(this._model);

  @override
  bool get isGpu => true;

  final CompiledModel _model;

  @override
  Float32List run(Float32List input) => _model.run([input]).first;

  @override
  void close() => _model.close();
}

/// A fixed input that looks like a normalised picture, for the GPU check.
Float32List _probeInput() {
  final out = Float32List(3 * MugFeatures.net * MugFeatures.net);
  var x = 12345;
  for (var i = 0; i < out.length; i++) {
    x = (x * 1103515245 + 12345) & 0x7fffffff;
    out[i] = (x / 0x7fffffff) * 4 - 2;
  }
  return out;
}

double _cosine(Float32List a, Float32List b) {
  var ab = 0.0, aa = 0.0, bb = 0.0;
  for (var i = 0; i < a.length; i++) {
    ab += a[i] * b[i];
    aa += a[i] * a[i];
    bb += b[i] * b[i];
  }
  return aa == 0 || bb == 0 ? 0 : ab / (math.sqrt(aa) * math.sqrt(bb));
}

/// The GPU runner when the GPU takes the model and gives the CPU's answer
/// (cosine >= [gpuParity] on a fixed input): the catalog vectors and T/M
/// were made on the CPU. Else null, and the CPU runs.
ModelRunner? _gpuIfSame(
  Uint8List bytes,
  ModelRunner cpu,
  GpuCompilationCache? cache,
) {
  CompiledModel? gpu;
  try {
    gpu = CompiledModel.fromBufferWithConfig(
      bytes,
      config: CompiledModelConfig.gpuWithCpuFallback(gpuCache: cache),
      onFallback: (e) => debugPrint('recognition: GPU unavailable ($e)'),
    );
    if (gpu.didFallback || !gpu.accelerators.contains(Accelerator.gpu)) {
      debugPrint('recognition: GPU not used (${gpu.accelerators})');
      gpu.close();
      return null;
    }
    final probe = _probeInput();
    final want = Float32List.fromList(cpu.run(probe));
    final watch = Stopwatch()..start();
    cpu.run(probe);
    final cpuMs = watch.elapsedMilliseconds;
    gpu.run([probe]);
    watch.reset();
    final got = gpu.run([probe]).first;
    final gpuMs = watch.elapsedMilliseconds;
    final cos = _cosine(want, got);
    final ok = cos >= gpuParity;
    debugPrint(
      'recognition: GPU ${ok ? 'on' : 'off'}: cosine to CPU '
      '${cos.toStringAsFixed(5)}, full ${gpu.isFullyAccelerated}, '
      'cpu $cpuMs ms, gpu $gpuMs ms',
    );
    if (!ok) {
      gpu.close();
      return null;
    }
    return _GpuRunner(gpu);
  } catch (e) {
    debugPrint('recognition: GPU failed ($e)');
    try {
      gpu?.close();
    } catch (_) {}
    return null;
  }
}

/// The user's references file as the isolate sees it: read again when its
/// size or time changes (a stat per look), so a reference learnt on the UI
/// side counts from the next look on.
class _RefsReader {
  _RefsReader(String path, this._sha8) : _file = File(path);

  final File _file;
  final Uint8List _sha8;
  (int, DateTime)? _seen;
  PersonalSet? _set;

  PersonalSet? current(MugIndex index) {
    try {
      final stat = _file.statSync();
      if (stat.type == FileSystemEntityType.notFound) {
        _seen = null;
        return _set = null;
      }
      final key = (stat.size, stat.modified);
      if (key == _seen) return _set;
      _seen = key;
      final refs = PersonalRefs.parse(
        _file.readAsBytesSync(),
        sha8: _sha8,
        dims: index.file.dims,
      );
      _set = refs == null || refs.entries.isEmpty
          ? null
          : index.personalSet(refs.entries);
      debugPrint('recognition: ${refs?.entries.length ?? 0} own references');
      return _set;
    } catch (_) {
      return _set = null;
    }
  }
}

/// True when every pixel is opaque: a box crop, not a cut-out. Its colour
/// histogram covers the whole picture, as in the benchmark (no mask).
bool _opaque(Uint8List rgba) {
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] != 255) return false;
  }
  return true;
}

/// How close the GPU's answer must be to the CPU's.
const double gpuParity = 0.999;

/// How many runs log the model's own time (diagnostics, first looks only).
int _logRuns = 20;

class _Init {
  const _Init(
    this.reply,
    this.model,
    this.vectors,
    this.bytes,
    this.sha8,
    this.refs,
  );
  final SendPort reply;

  /// The user's own references ([PersonalRefs]), read again when it changes.
  final String refs;
  final String model;
  final String vectors;
  final int bytes;
  final Uint8List sha8;
}

class _Request {
  const _Request(this.pixels, this.reply);
  final TransferableTypedData pixels;
  final SendPort reply;
}

/// A handle on the matcher isolate. A reply that does not come (the isolate
/// died, or hangs) ends in a [MatcherException] instead of a wait for ever.
class _IsolateWorker implements MatcherWorker {
  _IsolateWorker._(
    this._isolate,
    this._send,
    this._exit,
    this._errors,
    this._gone,
    this.keepLoaded,
  );

  @override
  final bool keepLoaded;

  static const Duration _loadTimeout = Duration(seconds: 60);
  static const Duration _matchTimeout = Duration(seconds: 20);

  final Isolate _isolate;
  final SendPort _send;
  final ReceivePort _exit;
  final ReceivePort _errors;
  final Future<void> _gone;

  static Future<MatcherWorker> start(
    File model,
    File vectors,
    VectorHeader header,
  ) async {
    final ready = ReceivePort();
    final exit = ReceivePort();
    final errors = ReceivePort();
    final gone = Completer<void>();
    exit.listen((_) {
      if (!gone.isCompleted) gone.complete();
    });
    final isolate = await Isolate.spawn(
      _main,
      _Init(
        ready.sendPort,
        model.path,
        vectors.path,
        header.modelBytes,
        header.modelSha8,
        PersonalRefs.fileIn(vectors.parent.parent.path).path,
      ),
      debugName: 'mug-matcher',
      onExit: exit.sendPort,
      onError: errors.sendPort,
    );
    errors.listen((e) => debugPrint('recognition: isolate error $e'));
    final first =
        await Future.any<Object?>([
          ready.first,
          gone.future.then((_) => 'The matcher stopped while loading.'),
        ]).timeout(
          _loadTimeout,
          onTimeout: () => 'Loading the model took too long.',
        );
    ready.close();
    if (first is (SendPort, bool)) {
      return _IsolateWorker._(
        isolate,
        first.$1,
        exit,
        errors,
        gone.future,
        first.$2,
      );
    }
    isolate.kill(priority: Isolate.immediate);
    exit.close();
    errors.close();
    throw MatcherException('$first');
  }

  @override
  Future<MatchResult> match(Uint8List pixels) async {
    final reply = ReceivePort();
    try {
      _send.send(
        _Request(TransferableTypedData.fromList([pixels]), reply.sendPort),
      );
      final r = await Future.any<Object?>([
        reply.first,
        _gone.then((_) => 'The matcher stopped.'),
      ]).timeout(_matchTimeout, onTimeout: () => 'The match took too long.');
      if (r is String) throw MatcherException(r);
      final (ids, scores, mine, catalog, auto, why, vector) =
          r
              as (
                List<String>,
                List<double>,
                List<bool>,
                List<double?>,
                bool,
                String?,
                Float32List,
              );
      return MatchResult(
        top: [
          for (var i = 0; i < ids.length; i++)
            MatchCandidate(
              ids[i],
              scores[i],
              personal: mine[i],
              catalogScore: catalog[i],
            ),
        ],
        autoAdd: auto,
        why: why,
        vector: vector,
      );
    } finally {
      reply.close();
    }
  }

  @override
  Future<void> stop() async {
    // Ask the isolate to close the model first, then end it: killing it at
    // once would skip `interpreter.close()` and leak the native memory.
    final done = ReceivePort();
    _send.send(done.sendPort);
    await Future.any<Object?>([done.first, _gone])
        .timeout(const Duration(seconds: 5), onTimeout: () => null);
    done.close();
    _isolate.kill(priority: Isolate.immediate);
    _exit.close();
    _errors.close();
  }
}

/// The isolate: checks and loads the vectors and the model, then answers
/// requests one by one. A load failure goes back as a String instead of the
/// port. A SendPort as a message means "close the model and say so".
void _main(_Init init) {
  final ReceivePort inbox = ReceivePort();
  final MugIndex index;
  final refs = _RefsReader(init.refs, init.sha8);
  final ModelRunner runner;
  final bool onGpu;
  try {
    final file = VectorFile.parse(File(init.vectors).readAsBytesSync());
    if (file.dims != MugFeatures.dims) {
      throw MatcherException(
        'Vectors of ${file.dims}, not ${MugFeatures.dims}.',
      );
    }
    index = MugIndex(file);
    // The model is read once, checked against what the vectors were made
    // with, and loaded from the very bytes that were checked.
    final bytes = File(init.model).readAsBytesSync();
    final digest = sha256.convert(bytes).bytes;
    var same = bytes.length == init.bytes;
    for (var i = 0; i < 8 && same; i++) {
      same = digest[i] == init.sha8[i];
    }
    if (!same) {
      throw const MatcherException(
        'The model is not the file the vectors were made with.',
      );
    }
    ModelRunner newCpu() => _CpuRunner(
      Interpreter.fromBuffer(bytes, options: InterpreterOptions()..threads = 4),
    );
    final cpu = newCpu();
    // The compiled GPU kernels are kept next to the model, keyed by its
    // hash, so a later load does not compile them again.
    final cache = GpuCompilationCache(
      directory: '${File(init.model).parent.path}/gpu-cache',
      key: [for (final b in init.sha8) b.toRadixString(16).padLeft(2, '0')]
          .join(),
    );
    final gpu = _gpuIfSame(bytes, cpu, cache);
    if (gpu != null) cpu.close();
    onGpu = gpu != null;
    runner = gpu == null ? cpu : FallbackRunner(gpu, newCpu);
    debugPrint(
      'recognition: loaded ${file.modelId}, ${file.count} vectors '
      '(${file.ids.length} mugs)',
    );
  } catch (e) {
    init.reply.send('The model or the vectors cannot be loaded ($e).');
    return;
  }
  // One run on a blank input before saying "ready": XNNPACK packs its weights
  // on the first invoke (about 300 ms on the phone), so no look pays it.
  try {
    runner.run(Float32List(3 * MugFeatures.net * MugFeatures.net));
  } catch (_) {
    // A real request reports the problem.
  }
  init.reply.send((inbox.sendPort, onGpu));
  inbox.listen((message) {
    if (message is! _Request) {
      runner.close();
      inbox.close();
      if (message is SendPort) message.send(true);
      return;
    }
    try {
      final pixels = message.pixels.materialize().asUint8List();
      final image = RgbaImage(MugFeatures.size, MugFeatures.size, pixels);
      final rgb = MugFeatures.compositeWhite(image);
      final box = _opaque(pixels);
      final mask = box
          ? (Uint8List(MugFeatures.size * MugFeatures.size)
              ..fillRange(0, MugFeatures.size * MugFeatures.size, 1))
          : MugFeatures.mugMask(image);
      final watch = Stopwatch()..start();
      final output = runner.run(MugFeatures.tensor(rgb));
      if (_logRuns-- > 0) {
        debugPrint('recognition: model ${watch.elapsedMilliseconds} ms');
      }
      final vector = MugFeatures.combine(
        output,
        MugFeatures.hsvHistogram(rgb, mask),
      );
      final r = index.search(
        vector,
        personal: refs.current(index),
        cutout: !box,
      );
      message.reply.send((
        [for (final c in r.top) c.mugId],
        [for (final c in r.top) c.score],
        [for (final c in r.top) c.personal],
        [for (final c in r.top) c.catalogScore],
        r.autoAdd,
        r.why,
        vector,
      ));
    } catch (e) {
      message.reply.send('The match failed ($e).');
    }
  });
}
