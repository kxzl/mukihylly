import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../logic/rgba_image.dart';

/// Reads and decodes image files with the engine's codecs. The file read is
/// async I/O and the decoding runs on the engine's own worker threads, so none
/// of it blocks the UI thread. Camera photos come out upright: the engine
/// applies the EXIF rotation while decoding.

/// Decodes [file], scaled down so its long side is at most [maxSide]. A smaller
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

/// The width and height of the image in [file], as the engine reads it (EXIF
/// rotation applied), without decoding the pixels. Throws if it is not an
/// image.
Future<(int, int)> readImageSize(File file) async {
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

/// Decodes encoded image [bytes] (a PNG from the segmenter, say) to RGBA.
Future<RgbaImage> decodeToRgba(Uint8List bytes) async {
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
