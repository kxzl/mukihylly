import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../logic/mug_matcher.dart';

/// The catalog vector file (`docs/SPEC.md`, section 6, "Catalog vectors"):
/// the match vectors of every catalog mug, the auto-add numbers and the twin
/// pairs. Little endian. Written by `tools/recognition`.
class VectorFile {
  VectorFile({
    required this.modelId,
    this.modelBytes = 0,
    Uint8List? modelSha8,
    required this.dims,
    required this.ids,
    required this.owner,
    required this.vectors,
    required this.threshold,
    required this.margin,
    required this.twins,
  }) : modelSha8 = modelSha8 ?? Uint8List(8);

  static const List<int> _magic = [0x4D, 0x4B, 0x56, 0x43]; // MKVC
  static const int version = 2;

  /// The vector storage types (`docs/SPEC.md` section 6): float32, float16,
  /// and int8 with one float32 scale per row. All are read into floats.
  static const int dtypeFloat32 = 0;
  static const int dtypeFloat16 = 1;
  static const int dtypeInt8 = 2;

  /// Names the model and the preprocessing the vectors came from. The app's
  /// model file must carry the same one.
  final String modelId;

  /// The exact size and the first 8 bytes of the SHA-256 of the model file
  /// these vectors were made with. Another model file gives other vectors.
  final int modelBytes;
  final Uint8List modelSha8;
  final int dims;

  /// The catalog mug ids, in file order.
  final List<String> ids;

  /// For each vector, the index into [ids] of its mug. Several vectors may
  /// belong to one mug.
  final Uint16List owner;

  /// `owner.length * dims` floats, row by row, each row of length 1.
  final Float32List vectors;

  /// Auto-add needs a best score at or above this.
  final double threshold;

  /// Auto-add needs the best score to lead the second by at least this.
  final double margin;

  /// Pairs of mug ids that look too alike to tell apart: never auto-added.
  final List<(String, String)> twins;

  int get count => owner.length;

  /// Reads a whole file. Throws [MatcherException] when it is not a vector
  /// file of version 2 with a known vector type (float32, float16, int8), is cut short, or carries numbers
  /// that would let every scan through (T or M not finite or out of range).
  static VectorFile parse(Uint8List bytes) {
    try {
      return _parse(bytes);
    } on RangeError {
      throw const MatcherException('The vector file is cut short.');
    } on FormatException {
      throw const MatcherException('The vector file has a bad text.');
    }
  }

  /// Reads only the fixed fields at the start: the model id, the vector count,
  /// the dimension and the auto-add numbers. Cheap enough for start-up.
  static VectorHeader parseHeader(Uint8List bytes) {
    try {
      return _header(ByteData.sublistView(bytes)).$1;
    } on RangeError {
      throw const MatcherException('The vector file is cut short.');
    } on FormatException {
      throw const MatcherException('The vector file has a bad text.');
    }
  }

  static (VectorHeader, int) _header(ByteData d) {
    for (var i = 0; i < 4; i++) {
      if (d.getUint8(i) != _magic[i]) {
        throw const MatcherException('Not a vector file.');
      }
    }
    var p = 4;
    final v = d.getUint16(p, Endian.little);
    p += 2;
    if (v != version) throw MatcherException('Vector file version $v.');
    final idLen = d.getUint16(p, Endian.little);
    p += 2;
    if (p + idLen > d.lengthInBytes) {
      throw const MatcherException('The vector file is cut short.');
    }
    final modelId = utf8.decode(Uint8List.sublistView(d, p, p + idLen));
    p += idLen;
    final modelBytes = d.getUint32(p, Endian.little);
    p += 4;
    final modelSha8 = Uint8List.fromList(Uint8List.sublistView(d, p, p + 8));
    p += 8;
    final dims = d.getUint16(p, Endian.little);
    p += 2;
    final dtype = d.getUint8(p);
    p += 1;
    if (dtype < dtypeFloat32 || dtype > dtypeInt8) {
      throw MatcherException('Vector dtype $dtype.');
    }
    final count = d.getUint32(p, Endian.little);
    p += 4;
    final idCount = d.getUint32(p, Endian.little);
    p += 4;
    final t = d.getFloat32(p, Endian.little);
    p += 4;
    final m = d.getFloat32(p, Endian.little);
    p += 4;
    // Fail closed: a T or M that is NaN, zero, negative or above 1 would
    // let every scan be added, so such a file is not read at all.
    if (!(t.isFinite && t > 0 && t <= 1 && m.isFinite && m >= 0 && m <= 1)) {
      throw const MatcherException('The vector file has bad T or M.');
    }
    return (
      VectorHeader(
        modelId: modelId,
        modelBytes: modelBytes,
        modelSha8: modelSha8,
        dims: dims,
        dtype: dtype,
        count: count,
        idCount: idCount,
        threshold: t,
        margin: m,
      ),
      p,
    );
  }

  static VectorFile _parse(Uint8List bytes) {
    final d = ByteData.sublistView(bytes);
    final (h, start) = _header(d);
    if (h.dims < 1 || h.count < 1 || h.idCount < 1) {
      throw const MatcherException('The vector file is empty.');
    }
    // The header says how much follows; check it against the real length
    // before anything is allocated (a bad count must not ask for gigabytes).
    if (start + h.minFileBytes > bytes.length) {
      throw const MatcherException('The vector file is cut short.');
    }
    var p = start;
    final ids = <String>[];
    for (var i = 0; i < h.idCount; i++) {
      final n = d.getUint16(p, Endian.little);
      p += 2;
      if (p + n > bytes.length) {
        throw const MatcherException('The vector file is cut short.');
      }
      ids.add(utf8.decode(bytes.sublist(p, p + n)));
      p += n;
    }
    final owner = Uint16List(h.count);
    for (var i = 0; i < h.count; i++) {
      final o = d.getUint16(p, Endian.little);
      if (o >= h.idCount) {
        throw const MatcherException('A vector has an unknown mug.');
      }
      owner[i] = o;
      p += 2;
    }
    final twinCount = d.getUint32(p, Endian.little);
    p += 4;
    final twins = <(String, String)>[];
    for (var i = 0; i < twinCount; i++) {
      final a = d.getUint16(p, Endian.little);
      final b = d.getUint16(p + 2, Endian.little);
      p += 4;
      if (a >= h.idCount || b >= h.idCount) {
        throw const MatcherException('A twin has an unknown mug.');
      }
      twins.add((ids[a], ids[b]));
    }
    p += (8 - p % 8) % 8;
    final n = h.count * h.dims;
    final scalesBytes = h.dtype == dtypeInt8 ? h.count * 4 : 0;
    if (bytes.length < p + scalesBytes + n * h.bytesPerValue) {
      throw const MatcherException('The vector file is cut short.');
    }
    final vectors = Float32List(n);
    switch (h.dtype) {
      case dtypeFloat32:
        for (var i = 0; i < n; i++) {
          final x = d.getFloat32(p + i * 4, Endian.little);
          if (!x.isFinite) throw const MatcherException(_badValue);
          vectors[i] = x;
        }
      case dtypeFloat16:
        for (var i = 0; i < n; i++) {
          final x = _half(d.getUint16(p + i * 2, Endian.little));
          if (!x.isFinite) throw const MatcherException(_badValue);
          vectors[i] = x;
        }
      default: // int8: count scales, then count x dims signed bytes
        final q = p + scalesBytes;
        for (var r = 0; r < h.count; r++) {
          final scale = d.getFloat32(p + r * 4, Endian.little);
          if (!scale.isFinite || scale < 0) {
            throw const MatcherException('The vector file has a bad scale.');
          }
          for (var k = 0; k < h.dims; k++) {
            vectors[r * h.dims + k] = d.getInt8(q + r * h.dims + k) * scale;
          }
        }
    }
    return VectorFile(
      modelId: h.modelId,
      modelBytes: h.modelBytes,
      modelSha8: h.modelSha8,
      dims: h.dims,
      ids: ids,
      owner: owner,
      vectors: vectors,
      threshold: h.threshold,
      margin: h.margin,
      twins: twins,
    );
  }
}

const String _badValue = 'The vector file has a value that is not a number.';

/// IEEE half precision to double.
double _half(int h) {
  final sign = (h & 0x8000) != 0 ? -1.0 : 1.0;
  final e = (h >> 10) & 0x1F;
  final m = h & 0x3FF;
  if (e == 0) return sign * m * 5.960464477539063e-8; // 2^-24
  if (e == 31) return m == 0 ? sign * double.infinity : double.nan;
  return sign * (1 + m / 1024) * math.pow(2, e - 15);
}

/// The fixed fields at the start of a [VectorFile].
class VectorHeader {
  const VectorHeader({
    required this.modelId,
    required this.modelBytes,
    required this.modelSha8,
    required this.dims,
    this.dtype = VectorFile.dtypeFloat32,
    required this.count,
    required this.idCount,
    required this.threshold,
    required this.margin,
  });

  final String modelId;
  final int modelBytes;
  final Uint8List modelSha8;
  final int dims;
  final int dtype;
  final int count;
  final int idCount;
  final double threshold;
  final double margin;

  /// The fewest bytes a whole file with this header can have (ids count at
  /// least their length field). A shorter file is cut off.
  int get minFileBytes =>
      count *
          (2 + dims * bytesPerValue + (dtype == VectorFile.dtypeInt8 ? 4 : 0)) +
      idCount * 2 +
      4;

  /// Bytes of one stored value: 4, 2 or 1 by [dtype].
  int get bytesPerValue => switch (dtype) {
    VectorFile.dtypeFloat16 => 2,
    VectorFile.dtypeInt8 => 1,
    _ => 4,
  };
}
