import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'photo_decode.dart';

/// Turns a PNG into a lossy WebP with alpha, or says it cannot. The user's own
/// photos are 512 px cut-outs of about 215 KB as PNG and about 20 KB as WebP
/// (owner decision 2026-12-19). Dart has no WebP encoder, so the phone does it.
abstract class PhotoEncoder {
  const PhotoEncoder();

  /// The WebP bytes of [png], or null when this phone cannot encode WebP or
  /// the encoding failed. Never throws: the caller then keeps the PNG.
  Future<Uint8List?> encodeWebp(Uint8List png);
}

/// Encodes through the platform channel of `MainActivity` (Android's
/// `Bitmap.compress`). Anywhere without that channel (iOS for now, the tests of
/// a plain Dart run) it answers null.
class ChannelPhotoEncoder extends PhotoEncoder {
  const ChannelPhotoEncoder({
    this.channel = defaultChannel,
    this.timeout = const Duration(seconds: 20),
  });

  static const MethodChannel defaultChannel = MethodChannel(
    'no.slob.mukihylly/photo_encoder',
  );

  /// Lossy quality of the colour. Android's encoder keeps the alpha lossless
  /// and has no setting for it (measured: edge identical, 18 to 38 KB a photo).
  static const int quality = 80;

  final MethodChannel channel;

  /// How long the phone may take. The encoder runs while a photo is locked and
  /// a backup waits for it, so an answer that never comes must not hang them:
  /// after this the answer is null and the PNG stays.
  final Duration timeout;

  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async {
    try {
      final out = await channel
          .invokeMethod<Uint8List>('encodeWebp', {
            'png': png,
            'quality': quality,
          })
          .timeout(timeout, onTimeout: () => null);
      return out == null || out.isEmpty ? null : out;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// The check a converted photo passes before it may replace its source: is
/// [webp] a picture that matches [source] (see [decodesAsImage])?
typedef WebpCheck = Future<bool> Function(Uint8List webp, Uint8List source);

/// Whether the Flutter engine can decode [webp], and the picture is the one
/// [source] (the PNG it was made from) shows: the same width and height, and,
/// when the source has transparent pixels (a cut-out), transparent pixels in
/// the result too. This is the check made before a converted photo replaces
/// its PNG, which is the only copy the user has of it.
Future<bool> decodesAsImage(Uint8List webp, Uint8List source) async {
  ui.Image? out;
  ui.Image? src;
  try {
    src = await _decode(source);
    out = await _decode(webp);
    if (src == null || out == null) return false;
    if (out.width != src.width || out.height != src.height) return false;
    if (await _hasTransparency(source)) return await _hasTransparency(webp);
    return true;
  } catch (_) {
    return false;
  } finally {
    out?.dispose();
    src?.dispose();
  }
}

Future<ui.Image?> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final image = (await codec.getNextFrame()).image;
    if (image.width <= 0 || image.height <= 0) {
      image.dispose();
      return null;
    }
    return image;
  } finally {
    codec.dispose();
  }
}

/// Whether any pixel of [picture] is not fully opaque.
Future<bool> _hasTransparency(Uint8List picture) async {
  final pixels = (await decodeToRgba(picture)).pixels;
  for (var i = 3; i < pixels.length; i += 4) {
    if (pixels[i] != 255) return true;
  }
  return false;
}
