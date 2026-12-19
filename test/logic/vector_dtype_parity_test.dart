import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/vector_file.dart';
import 'package:mukihylly/logic/mug_index.dart';

/// Writes a vector file of the given dtype the way `recog/vectors.py` does
/// (int8: scale = max|row| / 127, rounded to the nearest, float16 by hand).
Uint8List _write(
  int dtype,
  List<Float32List> rows,
  List<int> owner,
  int ids, {
  double t = 0.8,
  double m = 0.04,
}) {
  final dims = rows.first.length;
  final b = BytesBuilder();
  void u16(int v) =>
      b.add((ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List());
  void u32(int v) =>
      b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  void f32(double v) => b.add(
    (ByteData(4)..setFloat32(0, v, Endian.little)).buffer.asUint8List(),
  );
  b.add(utf8.encode('MKVC'));
  u16(2);
  u16(1);
  b.add(utf8.encode('t'));
  u32(1234);
  b.add(Uint8List(8));
  u16(dims);
  b.addByte(dtype);
  u32(rows.length);
  u32(ids);
  f32(t);
  f32(m);
  for (var i = 0; i < ids; i++) {
    u16(2);
    b.add(utf8.encode(_id(i)));
  }
  for (final o in owner) {
    u16(o);
  }
  u32(0);
  b.add(Uint8List((8 - b.length % 8) % 8));
  if (dtype == VectorFile.dtypeInt8) {
    final scales = [
      for (final r in rows) r.map((x) => x.abs()).reduce(math.max) / 127.0,
    ];
    for (final s in scales) {
      f32(s);
    }
    for (var r = 0; r < rows.length; r++) {
      for (final x in rows[r]) {
        b.addByte(
          (x /
                      (ByteData(4)..setFloat32(0, scales[r], Endian.little))
                          .getFloat32(0, Endian.little))
                  .round()
                  .clamp(-127, 127) &
              0xFF,
        );
      }
    }
  } else if (dtype == VectorFile.dtypeFloat16) {
    for (final r in rows) {
      for (final x in r) {
        u16(_toHalf(x));
      }
    }
  } else {
    for (final r in rows) {
      for (final x in r) {
        f32(x);
      }
    }
  }
  return b.takeBytes();
}

String _id(int i) =>
    String.fromCharCode(97 + i ~/ 26) + String.fromCharCode(97 + i % 26);

int _toHalf(double x) {
  // Round to nearest by search over the 16-bit patterns near the estimate;
  // enough for values in [-1, 1].
  if (x == 0) return 0;
  final sign = x < 0 ? 0x8000 : 0;
  final a = x.abs();
  var e = (math.log(a) / math.ln2).floor();
  if (e < -14) e = -14;
  final m =
      ((a / math.pow(2, e) - (e == -14 && a < math.pow(2, -14) ? 0 : 1)) * 1024)
          .round();
  final isSub = a < math.pow(2, -14);
  if (isSub) return sign | (a / math.pow(2, -24)).round();
  return sign | (((e + 15) << 10) + m);
}

Float32List _unit(math.Random r, int dims) {
  final v = Float32List(dims);
  var n = 0.0;
  for (var i = 0; i < dims; i++) {
    v[i] = r.nextDouble() * 2 - 1;
    n += v[i] * v[i];
  }
  n = math.sqrt(n);
  for (var i = 0; i < dims; i++) {
    v[i] /= n;
  }
  return v;
}

void main() {
  const mugs = 212, copies = 4, dims = 576;
  final rnd = math.Random(7);
  final rows = <Float32List>[];
  final owner = <int>[];
  for (var m = 0; m < mugs; m++) {
    final base = _unit(rnd, dims);
    for (var c = 0; c < copies; c++) {
      final v = Float32List.fromList(base);
      if (c > 0) {
        var n = 0.0;
        for (var i = 0; i < dims; i++) {
          v[i] += (rnd.nextDouble() - 0.5) * 0.08;
          n += v[i] * v[i];
        }
        n = math.sqrt(n);
        for (var i = 0; i < dims; i++) {
          v[i] /= n;
        }
      }
      rows.add(v);
      owner.add(m);
    }
  }
  // Queries: a catalog row with noise (should hit), a mix of two mugs (an
  // ambiguous one, near T and M), and a stranger.
  final queries = <Float32List>[];
  final truth = <String?>[];
  for (var i = 0; i < 300; i++) {
    final ai = rnd.nextInt(rows.length);
    final a = rows[ai];
    final b = rows[rnd.nextInt(rows.length)];
    final w = i % 3 == 0 ? 0.0 : (i % 3 == 1 ? 0.35 : 0.5);
    final noise = 0.03 + (i % 10) * 0.012;
    final q = Float32List(dims);
    var n = 0.0;
    for (var k = 0; k < dims; k++) {
      q[k] = ((1 - w) * a[k] + w * b[k] + (rnd.nextDouble() - 0.5) * noise)
          .toDouble();
      n += q[k] * q[k];
    }
    n = math.sqrt(n);
    for (var k = 0; k < dims; k++) {
      q[k] /= n;
    }
    queries.add(q);
    truth.add(w < 0.5 ? _id(owner[ai]) : null);
  }
  truth.addAll([for (var i = 0; i < 30; i++) null]);
  queries.addAll([for (var i = 0; i < 30; i++) _unit(rnd, dims)]);

  MugIndex index(int dtype) =>
      MugIndex(VectorFile.parse(_write(dtype, rows, owner, mugs)));

  test(
    'int8 and float16 files give the same top 1, top 5 and auto-add as float32',
    () {
      final f32 = index(VectorFile.dtypeFloat32);
      var autos = 0;
      var right1 = 0, right5 = 0;
      for (var i = 0; i < queries.length; i++) {
        final a = f32.search(queries[i]);
        if (truth[i] == null) continue;
        if (a.top.first.mugId == truth[i]) right1++;
        if (a.top.any((c) => c.mugId == truth[i])) right5++;
      }
      for (final dtype in [VectorFile.dtypeFloat16, VectorFile.dtypeInt8]) {
        final other = index(dtype);
        var autoDiff = 0, r1 = 0, r5 = 0;
        for (var i = 0; i < queries.length; i++) {
          final a = f32.search(queries[i]), b = other.search(queries[i]);
          expect(
            b.top.first.mugId,
            a.top.first.mugId,
            reason: 'dtype $dtype top 1',
          );
          final shared = b.top
              .map((c) => c.mugId)
              .toSet()
              .intersection(a.top.map((c) => c.mugId).toSet());
          // ranks 4 and 5 of random vectors differ by less than the rounding
          expect(
            shared.length,
            greaterThanOrEqualTo(4),
            reason: 'dtype $dtype top 5',
          );
          expect(b.top.first.score, closeTo(a.top.first.score, 0.01));
          if (a.autoAdd != b.autoAdd) autoDiff++;
          if (a.autoAdd) autos++;
          if (truth[i] != null) {
            if (b.top.first.mugId == truth[i]) r1++;
            if (b.top.any((c) => c.mugId == truth[i])) r5++;
          }
        }
        expect(r1, right1, reason: 'dtype $dtype top-1 hits');
        expect(r5, right5, reason: 'dtype $dtype top-5 hits');
        // A score within 0.01 of T or M may tip either way; keep that to a handful.
        expect(autoDiff, lessThanOrEqualTo(2), reason: 'dtype $dtype auto-add');
      }
      expect(autos, greaterThan(20), reason: 'the fixture must auto-add some');
    },
  );

  test('int8 file is a quarter of the float32 size', () {
    final big = _write(VectorFile.dtypeFloat32, rows, owner, mugs).length;
    final small = _write(VectorFile.dtypeInt8, rows, owner, mugs).length;
    expect(small / big, lessThan(0.27));
  });
}
