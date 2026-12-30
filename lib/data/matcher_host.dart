import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/mug_matcher.dart';
import '../logic/png_encoder.dart';
import '../logic/rgba_image.dart';
import 'recognition_state.dart';
import 'tflite_mug_matcher.dart';

/// The scanner of the running app. The screens hold this one matcher for good;
/// the matcher inside is made again when the quick scan files change, so a
/// download works without a restart.
///
/// A swap never cuts a running match short: new calls go to the new matcher,
/// and the old one is disposed, which first finishes what it was given. That
/// frees its model and its isolate.
class MatcherHost implements PixelMugMatcher, LearningMatcher {
  MatcherHost({required this.load, this.files, this.modelOf = _modelOfTflite}) {
    files?.addListener(_onFiles);
  }

  /// Makes a matcher for the files on the phone now, or null.
  final Future<MugMatcher?> Function() load;

  /// The files. A change of them makes a new matcher.
  final ValueListenable<RecognitionState>? files;

  /// Which model a matcher runs. Tests pass their own.
  final String Function(MugMatcher matcher) modelOf;

  /// This host while there is a matcher inside it, else null.
  final ValueNotifier<MugMatcher?> current = ValueNotifier(null);

  MugMatcher? _inner;
  Object? _loadedFor;
  bool _disposed = false;
  Future<void> _reloading = Future.value();
  Future<void> _learning = Future.value();

  /// The model each match vector was made with.
  final Expando<String> _madeWith = Expando('model');

  static String _modelOfTflite(MugMatcher m) =>
      m is TfliteMugMatcher ? m.header.modelSha8.join('.') : '';

  Object? _key() {
    final s = files?.value;
    if (s == null) return null;
    return (
      s.hasModel,
      s.hasVectors,
      s.modelSha,
      s.vectorsSha,
      s.modelBytes,
      s.vectorsBytes,
    );
  }

  void _onFiles() {
    if (!(files?.value.downloading ?? false)) unawaited(reload());
  }

  /// Brings the matcher up to the files on the phone, and returns [current].
  /// Cheap when nothing changed. Never throws.
  Future<MugMatcher?> reload() {
    final job = _reloading.then((_) => _reload());
    _reloading = job.then((_) {}, onError: (_) {});
    return _reloading.then((_) => current.value);
  }

  Future<void> _reload() async {
    if (_disposed) return;
    final key = _key();
    if (_inner != null && key == _loadedFor) return;
    MugMatcher? next;
    try {
      next = await load();
    } catch (e) {
      debugPrint('recognition: not loaded ($e)');
    }
    if (_disposed) {
      _release(next);
      return;
    }
    final old = _inner;
    _inner = next;
    _loadedFor = key;
    current.value = next == null ? null : this;
    if (!identical(old, next)) _release(old);
  }

  static void _release(MugMatcher? m) {
    if (m != null) unawaited(m.dispose().catchError((_) {}));
  }

  Future<MatchResult> _match(
    Future<MatchResult> Function(MugMatcher m) run,
  ) async {
    final m = _inner;
    if (m == null) {
      throw const MatcherException('There is no scanner on the phone.');
    }
    final model = modelOf(m);
    final result = await run(m);
    final vector = result.vector;
    if (vector != null) _madeWith[vector] = model;
    return result;
  }

  @override
  Future<MatchResult> match(Uint8List cutout) => _match((m) => m.match(cutout));

  @override
  Future<MatchResult> matchPixels(RgbaImage image) => _match(
    (m) =>
        m is PixelMugMatcher ? m.matchPixels(image) : m.match(encodePng(image)),
  );

  /// Loads the model before the first real look. Never throws.
  Future<void> warmUp() async {
    final m = _inner;
    if (m is TfliteMugMatcher) await m.warmUp();
  }

  /// One change of the user's references at a time, also across a swap (the
  /// old and the new matcher write the same file). A vector of another model
  /// than the one here now is dropped: it would mean nothing to this one.
  Future<void> _teach(
    Float32List vector,
    Future<void> Function(LearningMatcher m) change,
  ) => _learning = _learning
      .then((_) async {
        final m = _inner;
        if (m is! LearningMatcher) return;
        final made = _madeWith[vector];
        if (made != null && made != modelOf(m!)) return;
        await change(m as LearningMatcher);
      })
      .catchError((_) {});

  @override
  Future<void> learn(String mugId, Float32List vector) =>
      _teach(vector, (m) => m.learn(mugId, vector));

  @override
  Future<void> unlearn(String mugId, Float32List vector) =>
      _teach(vector, (m) => m.unlearn(mugId, vector));

  @override
  Future<Float32List?> forget(String mugId, Float32List look) async {
    Float32List? gone;
    await _teach(look, (m) async {
      gone = await m.forget(mugId, look);
      // The model of the look it was nearest to, should it be kept again.
      if (gone case final Float32List v) _madeWith[v] = _madeWith[look];
    });
    return gone;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    files?.removeListener(_onFiles);
    final m = _inner;
    _inner = null;
    current.value = null;
    await m?.dispose();
  }
}
