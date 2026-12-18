import 'dart:async';
import 'dart:io';
import 'dart:isolate';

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

/// The on-device mug recogniser (`docs/SPEC.md`, section 4, Quick scan): the
/// DINOv2-small TFLite model and the catalog vectors, both from
/// `<documents>/recognition/` (put there by `tools/recognition`, never in the
/// APK), run in one long-lived isolate.
///
/// The files are only checked at start-up; the model is loaded by the first
/// [match], so a phone that never scans pays nothing. One match at a time:
/// calls queue.
class TfliteMugMatcher implements MugMatcher {
  TfliteMugMatcher._(this._model, this._vectors, this.header, this._decode);

  /// The folder name inside the documents folder.
  static const String folder = 'recognition';
  static const String modelFile = 'model.tflite';
  static const String vectorsFile = 'catalog.vec';

  /// The matcher for the files in `<[documents]>/recognition/`, or null when
  /// either is missing or the vector file is not one this app reads. Never
  /// throws. Reads the start of the vector file only.
  static Future<TfliteMugMatcher?> ifInstalled(
    Directory documents, {
    CutoutDecoder decode = decodeToRgba,
  }) async {
    try {
      final model = File('${documents.path}/$folder/$modelFile');
      final vectors = File('${documents.path}/$folder/$vectorsFile');
      if (!await model.exists() || !await vectors.exists()) return null;
      final raf = await vectors.open();
      final Uint8List head;
      try {
        head = await raf.read(256);
      } finally {
        await raf.close();
      }
      final header = VectorFile.parseHeader(head);
      debugPrint(
        'recognition: installed ${header.modelId}, ${header.count} vectors '
        'of ${header.dims}, ${header.idCount} mugs, '
        'T ${header.threshold.toStringAsFixed(3)}, '
        'M ${header.margin.toStringAsFixed(3)}',
      );
      return TfliteMugMatcher._(model, vectors, header, decode);
    } catch (e) {
      debugPrint('recognition: not installed ($e)');
      return null;
    }
  }

  final File _model;
  final File _vectors;
  final CutoutDecoder _decode;

  /// The start of the vector file, read at start-up.
  final VectorHeader header;

  Future<_Worker>? _worker;
  Future<void> _queue = Future.value();
  bool _disposed = false;

  @override
  Future<MatchResult> match(Uint8List cutout) {
    if (_disposed) throw const MatcherException('The matcher is disposed.');
    final done = _queue.then((_) => _matchNow(cutout));
    // The next call waits for this one, whatever its outcome.
    _queue = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<MatchResult> _matchNow(Uint8List cutout) async {
    final RgbaImage image;
    try {
      image = await _decode(cutout);
    } catch (e) {
      throw MatcherException('The cut-out cannot be read ($e).');
    }
    if (image.width != MugFeatures.size || image.height != MugFeatures.size) {
      throw MatcherException(
        'The cut-out is ${image.width}x${image.height}, not 512x512.',
      );
    }
    final worker = await (_worker ??= _Worker.start(_model, _vectors));
    return worker.match(image.pixels);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _queue;
      final worker = _worker;
      if (worker != null) (await worker).stop();
    } catch (_) {
      // The worker never started: nothing to stop.
    }
  }
}

class _Init {
  const _Init(this.reply, this.model, this.vectors);
  final SendPort reply;
  final String model;
  final String vectors;
}

class _Request {
  const _Request(this.pixels, this.reply);
  final TransferableTypedData pixels;
  final SendPort reply;
}

/// A handle on the matcher isolate.
class _Worker {
  _Worker(this._isolate, this._send);

  final Isolate _isolate;
  final SendPort _send;

  static Future<_Worker> start(File model, File vectors) async {
    final ready = ReceivePort();
    final isolate = await Isolate.spawn(
      _main,
      _Init(ready.sendPort, model.path, vectors.path),
      debugName: 'mug-matcher',
    );
    final first = await ready.first;
    if (first is SendPort) return _Worker(isolate, first);
    isolate.kill(priority: Isolate.immediate);
    throw MatcherException('$first');
  }

  Future<MatchResult> match(Uint8List pixels) async {
    final reply = ReceivePort();
    _send.send(
      _Request(TransferableTypedData.fromList([pixels]), reply.sendPort),
    );
    final r = await reply.first;
    if (r is String) throw MatcherException(r);
    final (ids, scores, auto, why) =
        r as (List<String>, List<double>, bool, String?);
    return MatchResult(
      top: [
        for (var i = 0; i < ids.length; i++) MatchCandidate(ids[i], scores[i]),
      ],
      autoAdd: auto,
      why: why,
    );
  }

  void stop() {
    _send.send(null);
    _isolate.kill();
  }
}

/// The isolate: loads the vectors and the model, then answers requests one by
/// one. A load failure goes back as a String instead of the port.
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
    interpreter = Interpreter.fromFile(
      File(init.model),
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
  init.reply.send(inbox.sendPort);
  final input = Uint8List(3 * MugFeatures.net * MugFeatures.net * 4);
  final output = Float32List(MugFeatures.clsDims);
  inbox.listen((message) {
    if (message is! _Request) {
      interpreter.close();
      inbox.close();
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
