import 'dart:io';
import 'dart:typed_data';

import 'rgba_image.dart';

/// Writes [image] as an 8-bit RGBA PNG.
///
/// Plain Dart on `dart:io`'s zlib, so it runs in a background isolate (the
/// `dart:ui` encoder needs the engine of the main isolate) and in unit tests.
/// Each row picks the PNG filter (none, sub, up, average or Paeth) that leaves
/// the smallest sum of bytes, which keeps a picture with a soft shadow small.
Uint8List encodePng(RgbaImage image) {
  final width = image.width;
  final height = image.height;
  final stride = width * 4;
  final raw = image.pixels;

  final filtered = Uint8List((stride + 1) * height);
  final candidates = List.generate(5, (_) => Uint8List(stride));
  for (var y = 0; y < height; y++) {
    var best = 0;
    var bestCost = 1 << 62;
    for (var type = 0; type < 5; type++) {
      final out = candidates[type];
      var cost = 0;
      for (var i = 0; i < stride; i++) {
        final x = raw[y * stride + i];
        final a = i >= 4 ? raw[y * stride + i - 4] : 0;
        final b = y > 0 ? raw[(y - 1) * stride + i] : 0;
        final c = (y > 0 && i >= 4) ? raw[(y - 1) * stride + i - 4] : 0;
        final int predicted = switch (type) {
          0 => 0,
          1 => a,
          2 => b,
          3 => (a + b) >> 1,
          _ => _paeth(a, b, c),
        };
        final v = (x - predicted) & 0xFF;
        out[i] = v;
        cost += v < 128 ? v : 256 - v;
      }
      if (cost < bestCost) {
        bestCost = cost;
        best = type;
      }
    }
    final row = y * (stride + 1);
    filtered[row] = best;
    filtered.setRange(row + 1, row + 1 + stride, candidates[best]);
  }

  final compressed = ZLibEncoder(level: 9).convert(filtered);
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 6) // colour type: RGBA
    ..setUint8(10, 0) // compression
    ..setUint8(11, 0) // filter method
    ..setUint8(12, 0); // no interlace

  final out = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..add(_chunk('IHDR', header.buffer.asUint8List()))
    ..add(_chunk('IDAT', Uint8List.fromList(compressed)))
    ..add(_chunk('IEND', Uint8List(0)));
  return out.toBytes();
}

int _paeth(int a, int b, int c) {
  final p = a + b - c;
  final pa = (p - a).abs();
  final pb = (p - b).abs();
  final pc = (p - c).abs();
  if (pa <= pb && pa <= pc) return a;
  return pb <= pc ? b : c;
}

Uint8List _chunk(String type, Uint8List data) {
  final out = Uint8List(12 + data.length);
  final view = ByteData.sublistView(out);
  view.setUint32(0, data.length);
  for (var i = 0; i < 4; i++) {
    out[4 + i] = type.codeUnitAt(i);
  }
  out.setRange(8, 8 + data.length, data);
  view.setUint32(8 + data.length, _crc32(out, 4, 8 + data.length));
  return out;
}

final Uint32List _crcTable = () {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    table[n] = c;
  }
  return table;
}();

int _crc32(Uint8List bytes, int start, int end) {
  var c = 0xFFFFFFFF;
  for (var i = start; i < end; i++) {
    c = _crcTable[(c ^ bytes[i]) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}
