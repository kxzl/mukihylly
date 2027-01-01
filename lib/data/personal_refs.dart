import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// The user's own references: the match vector of a live look the user
/// confirmed, per mug (`docs/plans/scan-strip-learn.md`). They only ever lift
/// their own mug's score. Kept on the phone and in the backup, never uploaded.
///
/// File layout (little-endian): `MKPR`, version byte 1, three zero bytes, the
/// first 8 bytes of the model's SHA-256, dims (u32), count (u32), then per
/// reference: id length (u16), the id in UTF-8, dims float32 values.
class PersonalRefs {
  PersonalRefs(this.sha8, this.dims, List<(String, Float32List)> entries)
    : entries = List.unmodifiable(entries);

  /// No references for the model with [sha8].
  PersonalRefs.empty(this.sha8, this.dims) : entries = const [];

  /// The file in the documents folder. Not in `recognition/`: removing the
  /// quick scan data must not remove what the user taught the phone.
  static const String fileName = 'personal_refs.bin';

  /// The most references a mug keeps; a new one replaces the oldest.
  static const int maxPerMug = 3;

  static const List<int> _magic = [0x4d, 0x4b, 0x50, 0x52]; // MKPR
  static const int _version = 1;

  /// The model the vectors were made with (first 8 bytes of its SHA-256).
  final Uint8List sha8;
  final int dims;

  /// Oldest first.
  final List<(String, Float32List)> entries;

  /// The file for the documents folder at [documentsPath].
  static File fileIn(String documentsPath) => File('$documentsPath/$fileName');

  /// The references in [bytes], or null when they are not a reference file,
  /// are cut off, or were made with another model ([sha8]) or size ([dims]):
  /// a vector of another model means nothing to this one.
  static PersonalRefs? parse(
    Uint8List bytes, {
    required Uint8List sha8,
    required int dims,
  }) {
    try {
      if (bytes.length < 24) return null;
      for (var i = 0; i < 4; i++) {
        if (bytes[i] != _magic[i]) return null;
      }
      if (bytes[4] != _version) return null;
      for (var i = 0; i < 8; i++) {
        if (bytes[8 + i] != sha8[i]) return null;
      }
      final data = ByteData.sublistView(bytes);
      if (data.getUint32(16, Endian.little) != dims) return null;
      final count = data.getUint32(20, Endian.little);
      var at = 24;
      final out = <(String, Float32List)>[];
      for (var n = 0; n < count; n++) {
        final idLength = data.getUint16(at, Endian.little);
        at += 2;
        final id = utf8.decode(bytes.sublist(at, at + idLength));
        at += idLength;
        final v = Float32List(dims);
        for (var k = 0; k < dims; k++) {
          v[k] = data.getFloat32(at, Endian.little);
          at += 4;
        }
        out.add((id, v));
      }
      if (at != bytes.length) return null;
      return PersonalRefs(Uint8List.fromList(sha8), dims, out);
    } on RangeError {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Whether the reference file [next] of a backup may replace [current]: yes
  /// when both were made with the same model, or when [current] is missing,
  /// holds no reference or is not a reference file. References of another model
  /// are of no use to this phone's.
  static Future<bool> mayReplace(File current, Uint8List next) async {
    final Uint8List now;
    try {
      now = await current.readAsBytes();
    } on PathNotFoundException {
      return true;
    }
    if (now.length <= 24) return true;
    for (var i = 0; i < 4; i++) {
      if (now[i] != _magic[i]) return true;
    }
    if (next.length < 24) return false;
    for (var i = 0; i < 16; i++) {
      if (now[i] != next[i]) return false;
    }
    return true;
  }

  Uint8List encode() {
    final b = BytesBuilder(copy: false)
      ..add(_magic)
      ..add([_version, 0, 0, 0])
      ..add(sha8);
    final head = ByteData(8)
      ..setUint32(0, dims, Endian.little)
      ..setUint32(4, entries.length, Endian.little);
    b.add(head.buffer.asUint8List());
    for (final (id, v) in entries) {
      final name = utf8.encode(id);
      b.add(
        (ByteData(
          2,
        )..setUint16(0, name.length, Endian.little)).buffer.asUint8List(),
      );
      b.add(name);
      final values = ByteData(dims * 4);
      for (var k = 0; k < dims; k++) {
        values.setFloat32(k * 4, v[k], Endian.little);
      }
      b.add(values.buffer.asUint8List());
    }
    return b.takeBytes();
  }

  /// With [vector] for [mugId] added; the mug's oldest goes beyond
  /// [maxPerMug].
  PersonalRefs add(String mugId, Float32List vector) {
    if (vector.length != dims) {
      throw ArgumentError('A vector of ${vector.length}, not $dims.');
    }
    final next = [...entries, (mugId, Float32List.fromList(vector))];
    var extra = next.where((e) => e.$1 == mugId).length - maxPerMug;
    next.removeWhere((e) => e.$1 == mugId && extra-- > 0);
    return PersonalRefs(sha8, dims, next);
  }

  /// Without the reference of [mugId] equal to [vector] (an Undo). [restore],
  /// the one that adding [vector] pushed out, is the mug's oldest again.
  PersonalRefs remove(
    String mugId,
    Float32List vector, {
    Float32List? restore,
  }) {
    final i = entries.lastIndexWhere(
      (e) => e.$1 == mugId && _same(e.$2, vector),
    );
    if (i < 0) return this;
    final next = [...entries]..removeAt(i);
    if (restore != null) {
      final oldest = next.indexWhere((e) => e.$1 == mugId);
      next.insert(oldest < 0 ? next.length : oldest, (mugId, restore));
    }
    return PersonalRefs(sha8, dims, next);
  }

  /// Without the reference of [mugId] that is nearest to [look] (the user said
  /// that [look] is another mug). Its other references stay.
  PersonalRefs removeNearest(String mugId, Float32List look) {
    var at = -1;
    var best = double.negativeInfinity;
    for (var i = 0; i < entries.length; i++) {
      final (id, v) = entries[i];
      if (id != mugId || v.length != look.length) continue;
      var dot = 0.0;
      for (var k = 0; k < v.length; k++) {
        dot += v[k] * look[k];
      }
      if (dot > best) {
        best = dot;
        at = i;
      }
    }
    if (at < 0) return this;
    return PersonalRefs(sha8, dims, [...entries]..removeAt(at));
  }

  static bool _same(Float32List a, Float32List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
