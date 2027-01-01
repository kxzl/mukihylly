import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../logic/rgba_image.dart';
import 'pack_image_provider.dart';

/// Reads and decodes image files. The file read is async I/O and the decoding
/// runs on worker threads, so none of it blocks the UI thread. Camera photos
/// come out upright: the EXIF rotation is applied while decoding.
///
/// On Android the phone decodes what the app needs the pixels of
/// (`PictureDecoder.kt`), not the engine. The engine decodes a HEIC at full size
/// before it scales it, and `Image.toByteData` waits for the graphics chip
/// while other threads may hand it work, which has frozen phones
/// (https://github.com/flutter/flutter/issues/186573).

/// Whether Android decodes. A seam for tests.
@visibleForTesting
bool nativeDecoding = Platform.isAndroid;

const MethodChannel _decoder = MethodChannel(
  'no.slob.mukihylly/picture_decoder',
);

/// The answer of `PictureDecoder.kt`, or null when the engine has to decode: an
/// iPhone, or Android before 9 (no HEIC and no Vulkan there). Throws when the
/// phone cannot decode the picture: the engine does not get it then, as it
/// ends the app when the memory runs out.
Future<T?> _native<T>(String method, Map<String, Object> source) async {
  if (!nativeDecoding) return null;
  try {
    return await _decoder
        .invokeMethod<T>(method, source)
        .timeout(const Duration(seconds: 20));
  } on PlatformException catch (e) {
    throw FormatException('The picture cannot be decoded: ${e.message}');
  }
}

Future<RgbaImage?> _nativeRgba(Map<String, Object> source) async {
  final answer = await _native<Map<Object?, Object?>>('rgba', source);
  return answer == null
      ? null
      : RgbaImage(
          answer['width']! as int,
          answer['height']! as int,
          answer['rgba']! as Uint8List,
        );
}

/// The straight RGBA pixels of [file], scaled down so its long side is at most
/// [maxSide]. Throws if the file is missing or not an image.
Future<RgbaImage> readScaled(File file, {required int maxSide}) async {
  final pixels = await _nativeRgba({'path': file.path, 'maxSide': maxSide});
  if (pixels != null) return pixels;
  final image = await decodeScaled(file, maxSide: maxSide);
  try {
    return await toRgba(image);
  } finally {
    image.dispose();
  }
}

/// The straight RGBA pixels of [image], with its long side at most [maxSide], as
/// the phone decodes them. Null when the engine has to: no decoder on this phone,
/// or a picture that is no file, pack entry or bytes. Throws if the phone cannot
/// decode it.
Future<RgbaImage?> pixelsByPhone(
  ImageProvider image, {
  required int maxSide,
}) async {
  if (!nativeDecoding) return null;
  return switch (image) {
    FileImage(:final file) => _nativeRgba({
      'path': file.path,
      'maxSide': maxSide,
    }),
    PackImageProvider(:final reader, :final name, :final read) => _nativeRgba({
      'bytes': await read(reader, name),
      'maxSide': maxSide,
    }),
    MemoryImage(:final bytes) => _nativeRgba({
      'bytes': bytes,
      'maxSide': maxSide,
    }),
    _ => null,
  };
}

/// As [readScaled], as the bytes of a PNG.
Future<Uint8List> readScaledPng(File file, {required int maxSide}) async {
  final png = await _native<Uint8List>('png', {
    'path': file.path,
    'maxSide': maxSide,
  });
  if (png != null) return png;
  final image = await decodeScaled(file, maxSide: maxSide);
  try {
    return await toPng(image);
  } finally {
    image.dispose();
  }
}

/// Decodes [file] with the engine, scaled down so its long side is at most
/// [maxSide]; for pixels use [readScaled]. A smaller
/// photo keeps its size. Throws if the file is missing or not an image.
Future<ui.Image> decodeScaled(File file, {required int maxSide}) async {
  final bytes = await file.readAsBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final longSide = max(descriptor.width, descriptor.height);
      final scale = longSide > maxSide ? maxSide / longSide : 1.0;
      final codec = await descriptor.instantiateCodec(
        targetWidth: max(1, (descriptor.width * scale).round()),
        targetHeight: max(1, (descriptor.height * scale).round()),
      );
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

/// The width and height of the image in [file], without decoding it on Android
/// 9 and newer. There the two may be swapped for a turned photo; elsewhere the
/// engine reads them, EXIF rotation applied. Throws if it is not an image.
Future<(int, int)> readImageSize(File file) async {
  final size = await _native<Map<Object?, Object?>>('size', {
    'path': file.path,
  });
  if (size != null) return (size['width']! as int, size['height']! as int);
  final buffer = await ui.ImmutableBuffer.fromUint8List(
    await file.readAsBytes(),
  );
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      return (descriptor.width, descriptor.height);
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

/// The straight (not premultiplied) RGBA pixels of [image].
Future<RgbaImage> toRgba(ui.Image image) async {
  final data = await image.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  if (data == null) throw const FormatException('The picture has no pixels.');
  return RgbaImage(
    image.width,
    image.height,
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

/// PNG bytes of [image], encoded by the engine.
Future<Uint8List> toPng(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) {
    throw const FormatException('The picture cannot be encoded.');
  }
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// The longest side [decodeToRgba] gives on Android: the pictures it gets (from
/// the segmenter, and the app's own) are smaller, and a huge one must not
/// exhaust the heap.
const int _maxBytesSide = 1600;

/// Decodes encoded image [bytes] (a PNG from the segmenter, say) to RGBA.
Future<RgbaImage> decodeToRgba(Uint8List bytes) async {
  final pixels = await _nativeRgba({'bytes': bytes, 'maxSide': _maxBytesSide});
  if (pixels != null) return pixels;
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      return await toRgba(image);
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
