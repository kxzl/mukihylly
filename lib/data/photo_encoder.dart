import 'dart:ui' as ui;

import 'package:flutter/services.dart';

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
  const ChannelPhotoEncoder({this.channel = defaultChannel});

  static const MethodChannel defaultChannel = MethodChannel(
    'dev.example.mukihylly/photo_encoder',
  );

  /// Lossy quality of the colour. Android's encoder keeps the alpha lossless
  /// and has no setting for it (measured: edge identical, 18 to 38 KB a photo).
  static const int quality = 80;

  final MethodChannel channel;

  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async {
    try {
      final out = await channel.invokeMethod<Uint8List>('encodeWebp', {
        'png': png,
        'quality': quality,
      });
      return out == null || out.isEmpty ? null : out;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// Whether the Flutter engine can decode [bytes] as an image (the check made
/// before a converted photo replaces its PNG).
Future<bool> decodesAsImage(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final ok = frame.image.width > 0 && frame.image.height > 0;
      frame.image.dispose();
      return ok;
    } finally {
      codec.dispose();
    }
  } catch (_) {
    return false;
  }
}
