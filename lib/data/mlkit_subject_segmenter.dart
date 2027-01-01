import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_subject_segmentation/google_mlkit_subject_segmentation.dart'
    as ml;

import '../logic/png_encoder.dart';
import '../logic/rgba_image.dart';
import '../logic/subject_segmenter.dart';
import 'capture_diagnostics.dart';
import 'photo_decode.dart';

/// The Android cutout, on ML Kit Subject Segmentation (the community package
/// `google_mlkit_subject_segmentation`: beta, no SLA, Android only). The model
/// comes through Google Play services, not the APK. This is the only file that
/// may import the plugin; callers use [SubjectSegmenter] only.
class MlKitSubjectSegmenter implements PixelSegmenter, CheckableSegmenter {
  /// [maxSide] is the longest side a photo is scaled to before the cutout.
  /// [isAndroid] is a seam for tests.
  MlKitSubjectSegmenter({
    this.maxSide = 1024,
    bool? isAndroid,
    this.liveChannel = const bool.fromEnvironment('MUKI_LIVE_SEG'),
  }) : _isAndroid = isAndroid ?? Platform.isAndroid;

  /// Whether the live scan cuts through [channel] (MUKI_LIVE_SEG). Only
  /// then does [warmUp] load the channel's segmenter: it is a second ML Kit
  /// model in memory, and the box-crop scan never uses it.
  final bool liveChannel;

  final int maxSide;
  final bool _isAndroid;
  ml.SubjectSegmenter? _client;

  /// Counts [release] calls: a warm-up or a cut that was overtaken by one makes
  /// no client, which nobody would free.
  int _releases = 0;

  ml.SubjectSegmenter get _segmenter => _client ??= ml.SubjectSegmenter(
    options: ml.SubjectSegmenterOptions(
      enableForegroundBitmap: true,
      enableForegroundConfidenceMask: false,
      enableMultipleSubjects: ml.SubjectResultOptions(
        enableConfidenceMask: false,
        enableSubjectBitmap: false,
      ),
    ),
  );

  /// The app's own channel to ML Kit (`MainActivity.kt`): RGBA in, the
  /// confidence mask out as one byte a pixel. No file, no PNG.
  static const MethodChannel channel = MethodChannel(
    'no.slob.mukihylly/segmenter',
  );

  @override
  Future<Cutout> cutPixels(RgbaImage image) async {
    if (!_isAndroid) {
      throw const SegmenterUnavailable('ML Kit cutout is Android only');
    }
    final Map<Object?, Object?>? reply;
    try {
      reply = await channel.invokeMapMethod<Object?, Object?>('mask', {
        'rgba': image.pixels,
        'width': image.width,
        'height': image.height,
      });
    } catch (e) {
      throw await _error(e);
    }
    final mask = reply?['mask'];
    if (mask is! Uint8List) throw const CutoutFailed('No subject found.');
    if (kCaptureDiagnostics) {
      debugPrint(
        '[muki-diag] segmenter: model ${reply?['modelMs']} ms, '
        'native ${reply?['totalMs']} ms',
      );
    }
    return applyMask(image, mask);
  }

  @override
  Future<void> warmUp() async {
    if (!_isAndroid) return;
    final releases = _releases;
    if (liveChannel) await _warmChannel();
    try {
      // A small grey square: enough to load the model.
      final dummy = RgbaImage.blank(64, 64);
      for (var i = 0; i < dummy.pixels.length; i += 4) {
        dummy.pixels.setRange(i, i + 4, const [128, 128, 128, 255]);
      }
      final file = await _tempFile(encodePng(dummy));
      try {
        if (releases != _releases) return;
        await _segmenter.processImage(ml.InputImage.fromFilePath(file.path));
      } finally {
        await _delete(file);
      }
    } catch (_) {
      // A failed warm-up changes nothing: the first real cut reports it.
    }
  }

  /// Loads the live scan's segmenter (a separate client) on a grey square.
  Future<void> _warmChannel() async {
    try {
      final grey = RgbaImage.blank(64, 64);
      grey.pixels.fillRange(0, grey.pixels.length, 128);
      await channel.invokeMethod<Object?>('mask', {
        'rgba': grey.pixels,
        'width': 64,
        'height': 64,
      });
    } catch (_) {
      // The first real cut reports it.
    }
  }

  @override
  Future<Cutout> cut(File photo) async {
    if (!_isAndroid) {
      throw const SegmenterUnavailable('ML Kit cutout is Android only');
    }
    final releases = _releases;
    void stillWanted() {
      if (releases != _releases) throw const CutoutFailed('released');
    }

    // The live scan's frames come as small BMP files: ML Kit reads them as
    // they are, which saves a decode and a PNG encode per look. If this phone
    // cannot, the PNG path below is used from then on.
    if (_bmpDirect && await _smallBmp(photo)) {
      try {
        stillWanted();
        final result = await _segmenter.processImage(
          ml.InputImage.fromFilePath(photo.path),
        );
        final bytes = result.foregroundBitmap;
        if (bytes == null) throw const CutoutFailed('No subject found.');
        return Cutout(await decodeToRgba(bytes));
      } on CutoutFailed {
        rethrow;
      } catch (e) {
        final mapped = await _error(e);
        if (mapped is SegmenterUnavailable) throw mapped;
        _bmpDirect = false;
      }
    }
    final File small;
    try {
      final image = await decodeScaled(photo, maxSide: maxSide);
      try {
        small = await _tempFile(await toPng(image));
      } finally {
        image.dispose();
      }
    } catch (e) {
      throw CutoutFailed('The photo could not be read: $e');
    }
    try {
      stillWanted();
      final result = await _segmenter.processImage(
        ml.InputImage.fromFilePath(small.path),
      );
      final bytes = result.foregroundBitmap;
      if (bytes == null) throw const CutoutFailed('No subject found.');
      return Cutout(await decodeToRgba(bytes));
    } on SegmenterUnavailable {
      rethrow;
    } on CutoutFailed {
      rethrow;
    } catch (e) {
      throw await _error(e);
    } finally {
      await _delete(small);
    }
  }

  bool _bmpDirect = true;

  /// [mapSegmenterError], and a phone without Google Play services is not
  /// waiting for a download: ML Kit words it the same, so ask the phone.
  Future<Exception> _error(Object error) async {
    final mapped = mapSegmenterError(error);
    if (mapped is! SegmenterDownloading) return mapped;
    try {
      if (await channel.invokeMethod<bool>('playServices') == false) {
        return SegmenterUnavailable(mapped.reason);
      }
    } catch (_) {
      // No answer: take ML Kit's word.
    }
    return mapped;
  }

  @override
  Future<SegmenterState> check() async {
    if (!_isAndroid) return SegmenterState.unavailable;
    final releases = _releases;
    File? file;
    try {
      final grey = RgbaImage.blank(64, 64);
      grey.pixels.fillRange(0, grey.pixels.length, 128);
      file = await _tempFile(encodePng(grey));
      // Released meanwhile: make no client that nobody would free.
      if (releases != _releases) return SegmenterState.downloading;
      await _segmenter.processImage(ml.InputImage.fromFilePath(file.path));
      return SegmenterState.ready;
    } catch (e) {
      return switch (await _error(e)) {
        SegmenterDownloading() => SegmenterState.downloading,
        SegmenterUnavailable() => SegmenterState.unavailable,
        // It ran: a failed picture is not a missing model.
        _ => SegmenterState.ready,
      };
    } finally {
      if (file != null) await _delete(file);
    }
  }

  /// True when [file] is a BMP no larger than [maxSide] (read from its
  /// header).
  Future<bool> _smallBmp(File file) async {
    if (!file.path.toLowerCase().endsWith('.bmp')) return false;
    try {
      final raf = await file.open();
      try {
        final head = await raf.read(26);
        if (head.length < 26 || head[0] != 0x42 || head[1] != 0x4D) {
          return false;
        }
        final d = ByteData.sublistView(head);
        final w = d.getInt32(18, Endian.little).abs();
        final h = d.getInt32(22, Endian.little).abs();
        return w > 0 && h > 0 && w <= maxSide && h <= maxSide;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> release() async {
    _releases++;
    final client = _client;
    _client = null;
    if (_isAndroid) {
      try {
        await channel.invokeMethod<void>('release');
      } catch (_) {
        // Nothing left to free.
      }
    }
    try {
      await client?.close();
    } catch (_) {
      // Nothing left to free.
    }
  }

  static Future<File> _tempFile(Uint8List png) async {
    final dir = await Directory.systemTemp.createTemp('cutout');
    final file = File('${dir.path}/photo.png');
    await file.writeAsBytes(png, flush: true);
    return file;
  }

  static Future<void> _delete(File file) async {
    try {
      await file.parent.delete(recursive: true);
    } catch (_) {
      // The cache folder is cleaned by the system anyway.
    }
  }
}

/// Turns an error from the plugin into one of the two exceptions callers know.
/// A missing plugin, or a model that Google Play services has not downloaded
/// (or cannot download), means unavailable; anything else means this photo
/// failed.
Exception mapSegmenterError(Object error) {
  if (error is MissingPluginException) {
    return const SegmenterUnavailable('plugin missing');
  }
  if (error is PlatformException) {
    final text = '${error.code} ${error.message}'.toLowerCase();
    // ML Kit's own words while Google Play fetches the model ("Waiting for the
    // subject segmentation optional module to be downloaded. Please wait.").
    // The plugin passes only the message, so the words are all there is.
    if (text.contains('waiting for') && text.contains('module')) {
      return SegmenterDownloading('${error.code}: ${error.message}');
    }
    const markers = ['module', 'download', 'play services', 'apiexception'];
    if (markers.any(text.contains)) {
      return SegmenterUnavailable('${error.code}: ${error.message}');
    }
    return CutoutFailed('${error.code}: ${error.message}');
  }
  return CutoutFailed('$error');
}
