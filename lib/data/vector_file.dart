import 'dart:convert';
import 'dart:typed_data';

import '../logic/mug_matcher.dart';

/// The catalog vector file (`docs/SPEC.md`, section 6, "Catalog vectors"):
/// the match vectors of every catalog mug, the auto-add numbers and the twin
/// pairs. Little endian. Written by `tools/recognition`.
class VectorFile {
  VectorFile({
    required this.modelId,
    required this.dims,
    required this.ids,
    required this.owner,
    required this.vectors,
    required this.threshold,
    required this.margin,
    required this.twins,
  });

  static const List<int> _magic = [0x4D, 0x4B, 0x56, 0x43]; // MKVC
  static const int version = 1;

  /// Names the model and the preprocessing the vectors came from. The app's
  /// model file must carry the same one.
  final String modelId;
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
  /// file of version 1 with float32 vectors, or is cut short.
  static VectorFile parse(Uint8List bytes) {
    try {
      return _parse(bytes);
    } on RangeError {
      throw const MatcherException('The vector file is cut short.');
    }
  }

  /// Reads only the fixed fields at the start: the model id, the vector count,
  /// the dimension and the auto-add numbers. Cheap enough for start-up.
  static VectorHeader parseHeader(Uint8List bytes) {
    try {
      return _header(ByteData.sublistView(bytes)).$1;
    } on RangeError {
      throw const MatcherException('The vector file is cut short.');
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
    final modelId = utf8.decode(
      d.buffer.asUint8List(d.offsetInBytes + p, idLen),
    );
    p += idLen;
    final dims = d.getUint16(p, Endian.little);
    p += 2;
    final dtype = d.getUint8(p);
    p += 1;
    if (dtype != 0) throw MatcherException('Vector dtype $dtype.');
    final count = d.getUint32(p, Endian.little);
    p += 4;
    final idCount = d.getUint32(p, Endian.little);
    p += 4;
    final t = d.getFloat32(p, Endian.little);
    p += 4;
    final m = d.getFloat32(p, Endian.little);
    p += 4;
    return (
      VectorHeader(
        modelId: modelId,
        dims: dims,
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
    var p = start;
    final ids = <String>[];
    for (var i = 0; i < h.idCount; i++) {
      final n = d.getUint16(p, Endian.little);
      p += 2;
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
    if (bytes.length < p + n * 4) {
      throw const MatcherException('The vector file is cut short.');
    }
    final vectors = Float32List(n);
    for (var i = 0; i < n; i++) {
      vectors[i] = d.getFloat32(p + i * 4, Endian.little);
    }
    return VectorFile(
      modelId: h.modelId,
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

/// The fixed fields at the start of a [VectorFile].
class VectorHeader {
  const VectorHeader({
    required this.modelId,
    required this.dims,
    required this.count,
    required this.idCount,
    required this.threshold,
    required this.margin,
  });

  final String modelId;
  final int dims;
  final int count;
  final int idCount;
  final double threshold;
  final double margin;
}
