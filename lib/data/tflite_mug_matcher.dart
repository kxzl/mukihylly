import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../logic/mug_features.dart';
import '../logic/mug_index.dart';
import '../logic/mug_matcher.dart';
import '../logic/rgba_image.dart';
import 'photo_decode.dart';
import 'vector_file.dart';

/// Decodes the bytes of a cut-out to pixels.
typedef CutoutDecoder = Future<RgbaImage> Function(Uint8List bytes);

/// The part of the matcher that holds the model: starts once, answers one
/// request at a time, stops. The real one is an isolate; tests give a fake.
abstract class MatcherWorker {
  Future<MatchResult> match(Uint8List pixels);

  /// Frees the model. Completes when it is freed.
  Future<void> stop();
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
class TfliteMugMatcher implements PixelMugMatcher {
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
      return (await starting, starting);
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
    final w = _worker;
    _worker = null;
    if (w != null) unawaited(w.then((x) => x.stop()).catchError((_) {}));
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

class _Init {
  const _Init(this.reply, this.model, this.vectors, this.bytes, this.sha8);
  final SendPort reply;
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
  _IsolateWorker._(this._isolate, this._send, this._exit, this._gone);

  static const Duration _loadTimeout = Duration(seconds: 60);
  static const Duration _matchTimeout = Duration(seconds: 20);

  final Isolate _isolate;
  final SendPort _send;
  final ReceivePort _exit;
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
    if (first is SendPort) {
      return _IsolateWorker._(isolate, first, exit, gone.future);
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
      final (ids, scores, auto, why) =
          r as (List<String>, List<double>, bool, String?);
      return MatchResult(
        top: [
          for (var i = 0; i < ids.length; i++)
            MatchCandidate(ids[i], scores[i]),
        ],
        autoAdd: auto,
        why: why,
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
  }
}

/// The isolate: checks and loads the vectors and the model, then answers
/// requests one by one. A load failure goes back as a String instead of the
/// port. A SendPort as a message means "close the model and say so".
void _main(_Init init) {
  final ReceivePort inbox = ReceivePort();
  final MugIndex index;
  final Interpreter interpreter;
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
    interpreter = Interpreter.fromBuffer(
      bytes,
      options: InterpreterOptions()..threads = 4,
    );
    debugPrint(
      'recognition: loaded ${file.modelId}, ${file.count} vectors '
      '(${file.ids.length} mugs)',
    );
  } catch (e) {
    init.reply.send('The model or the vectors cannot be loaded ($e).');
    return;
  }
  final input = Uint8List(3 * MugFeatures.net * MugFeatures.net * 4);
  final output = Float32List(MugFeatures.clsDims);
  // One run on a blank input before saying "ready": XNNPACK packs its weights
  // on the first invoke (about 300 ms on the phone), so no look pays it.
  try {
    interpreter.run(input, output);
  } catch (_) {
    // A real request reports the problem.
  }
  init.reply.send(inbox.sendPort);
  inbox.listen((message) {
    if (message is! _Request) {
      interpreter.close();
      inbox.close();
      if (message is SendPort) message.send(true);
      return;
    }
    try {
      final pixels = message.pixels.materialize().asUint8List();
      final image = RgbaImage(MugFeatures.size, MugFeatures.size, pixels);
      final rgb = MugFeatures.compositeWhite(image);
      final mask = MugFeatures.mugMask(image);
      final tensor = MugFeatures.tensor(rgb);
      input.buffer.asFloat32List().setAll(0, tensor);
      interpreter.run(input, output);
      final vector = MugFeatures.combine(
        output,
        MugFeatures.hsvHistogram(rgb, mask),
      );
      final r = index.search(vector);
      message.reply.send((
        [for (final c in r.top) c.mugId],
        [for (final c in r.top) c.score],
        r.autoAdd,
        r.why,
      ));
    } catch (e) {
      message.reply.send('The match failed ($e).');
    }
  });
}
