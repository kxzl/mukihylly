// The phone's picture steps for a shop photo, on the host: mask check, style C
// bake or print card, plain crop fallback. Input and output are files, so the
// segmenter and the vector step can run elsewhere (tools/recognition/replay).
//
//   MUKI_REPLAY_DIR=<work> flutter test tool/replay/replay_bake_test.dart
//
// <work>/raw/input/<id>.rgba is the photo (at most 1024 a side) and
// <work>/raw/cut/<segmenter>/<id>.rgba its cut-out (alpha = mask); both are
// 8 bytes of header (width, height, uint32 little-endian) and straight RGBA.
// Writes <work>/baked/<segmenter>/<id>.png and <work>/baked/<segmenter>.json
// (what each mug got: cutout, card or plain, and why). Segmenter "plain" is the
// plain crop for every mug. MUKI_REPLAY_SEGS=a,b limits the segmenters.
// Skipped without MUKI_REPLAY_DIR.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/normalize_photo.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';

RgbaImage _read(File f) {
  final b = f.readAsBytesSync();
  final h = ByteData.sublistView(b, 0, 8);
  final w = h.getUint32(0, Endian.little);
  final ht = h.getUint32(4, Endian.little);
  return RgbaImage(w, ht, Uint8List.fromList(b.sublist(8)));
}

void main() {
  final dir = Platform.environment['MUKI_REPLAY_DIR'];
  test('replay bake', () {
    final work = Directory(dir!);
    final inputs = Directory('${work.path}/raw/input')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.rgba'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final only = Platform.environment['MUKI_REPLAY_SEGS']?.split(',');
    final segs = <String>[
      'plain',
      ...Directory('${work.path}/raw/cut')
          .listSync()
          .whereType<Directory>()
          .map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last),
    ].where((s) => only == null || only.contains(s)).toList();
    for (final seg in segs) {
      final out = Directory('${work.path}/baked/$seg')
        ..createSync(recursive: true);
      final log = <String, Map<String, Object?>>{};
      for (final f in inputs) {
        final id = f.uri.pathSegments.last.replaceAll('.rgba', '');
        final photo = _read(f);
        final watch = Stopwatch()..start();
        Uint8List png;
        String kind;
        String? why;
        if (seg == 'plain') {
          png = encodePng(squareToCanvas(photo));
          kind = 'plain';
        } else {
          final cut = _read(File('${work.path}/raw/cut/$seg/$id.rgba'));
          final verdict = checkMask(cut);
          if (verdict != MaskVerdict.ok) {
            png = encodePng(squareToCanvas(photo));
            kind = 'plain';
            why = 'mask: ${verdict.name}';
          } else {
            try {
              final sp = bakeOrNormalize(cut, id);
              png = sp.png;
              kind = sp.cutout ? 'cutout' : 'card';
              why = sp.why;
            } on NormalizeFailed catch (e) {
              png = encodePng(squareToCanvas(photo));
              kind = 'plain';
              why = '$e';
            }
          }
        }
        File('${out.path}/$id.png').writeAsBytesSync(png);
        log[id] = {'kind': kind, 'why': why, 'ms': watch.elapsedMilliseconds};
      }
      File('${work.path}/baked/$seg.json')
          .writeAsStringSync(const JsonEncoder.withIndent(' ').convert(log));
    }
  }, skip: dir == null ? 'set MUKI_REPLAY_DIR' : false, timeout: Timeout.none);
}
