import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/models/mug.dart';

/// Stand-in mug pictures for the screenshots: invented mugs, drawn here, with
/// the look of a baked cut-out (a paper margin, a pencil edge line, a flat
/// shadow). They are not the pack pictures and carry no Moomin art. The real
/// pack pictures are photos, so a real shot will look more detailed.
class ShotPictures extends CatalogImages {
  ShotPictures({
    required super.pack,
    required super.refresh,
    required this.pics,
    this.credits = const {},
  });

  /// What the pack entry of a picture says, by mug id (`PackEntry.credit`).
  final Map<String, String> credits;

  /// PNG bytes by mug id.
  final Map<String, Uint8List> pics;

  @override
  bool get active => true;

  @override
  ImageProvider? forMug(Mug mug, {ImageProvider? own}) {
    if (own != null) return own;
    final bytes = pics[mug.id];
    return bytes == null ? null : MemoryImage(bytes);
  }

  @override
  bool isCutout(Mug mug) => pics.containsKey(mug.id);

  @override
  String? creditOf(Mug mug) => CatalogImages.shownCredit(
    pics.containsKey(mug.id) ? credits[mug.id] : null,
    mug.photoCredit,
  );
}

const _glaze = [
  0xFFFAF6EC,
  0xFFFAF6EC,
  0xFFF3E3C2,
  0xFF7FA8B8,
  0xFFFAF6EC,
  0xFFE9B8B0,
];
const _print = [
  0xFFC8553D,
  0xFF3F7D5C,
  0xFF5B6FA8,
  0xFFF6EFE0,
  0xFFD9A441,
  0xFF8A5B8F,
];

/// A 256 px PNG of an invented mug. [variant] picks the colours and print.
Future<Uint8List> standInMug(int variant) async {
  const s = 256.0;
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec, const ui.Rect.fromLTWH(0, 0, s, s));
  final glaze = ui.Color(_glaze[variant % 6]);
  final ink = ui.Color(_print[variant % 6]);
  final body = ui.RRect.fromRectAndCorners(
    const ui.Rect.fromLTWH(46, 54, 112, 146),
    bottomLeft: const ui.Radius.circular(26),
    bottomRight: const ui.Radius.circular(26),
    topLeft: const ui.Radius.circular(6),
    topRight: const ui.Radius.circular(6),
  );
  final handle = ui.Path()
    ..moveTo(156, 84)
    ..cubicTo(204, 74, 214, 146, 152, 166);
  final silhouette = ui.Path()
    ..addRRect(body)
    ..addPath(handle, ui.Offset.zero);
  ui.Paint stroke(double w, ui.Color c) => ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = ui.StrokeJoin.round
    ..strokeCap = ui.StrokeCap.round
    ..color = c;
  // Flat shadow, paper margin, pencil edge.
  canvas.save();
  canvas.translate(7, 9);
  canvas.drawPath(silhouette, stroke(22, const ui.Color(0x30000000)));
  canvas.drawRRect(body, ui.Paint()..color = const ui.Color(0x30000000));
  canvas.restore();
  canvas.drawPath(silhouette, stroke(26, const ui.Color(0xFF4A4458)));
  canvas.drawRRect(
    body.inflate(12),
    ui.Paint()..color = const ui.Color(0xFF4A4458),
  );
  canvas.drawPath(silhouette, stroke(23, const ui.Color(0xFFFBF8F0)));
  canvas.drawRRect(
    body.inflate(10.5),
    ui.Paint()..color = const ui.Color(0xFFFBF8F0),
  );
  // The handle ring.
  canvas.drawPath(handle, stroke(15, const ui.Color(0xFF4A4458)));
  canvas.drawPath(handle, stroke(11.5, glaze));
  // The body with soft shading.
  canvas.drawRRect(
    body,
    ui.Paint()
      ..shader = ui.Gradient.linear(
        const ui.Offset(46, 0),
        const ui.Offset(158, 0),
        [glaze, glaze, ui.Color.lerp(glaze, const ui.Color(0xFF6B6478), 0.28)!],
        [0, 0.55, 1],
      ),
  );
  canvas.drawRRect(body, stroke(2.4, const ui.Color(0xFF4A4458)));
  canvas.drawOval(
    const ui.Rect.fromLTWH(48, 52, 108, 14),
    ui.Paint()..color = ui.Color.lerp(glaze, const ui.Color(0xFF6B6478), 0.35)!,
  );
  // The print.
  switch (variant % 6) {
    case 0:
      for (final y in [96.0, 108.0]) {
        canvas.drawRect(
          ui.Rect.fromLTWH(46, y, 112, 7),
          ui.Paint()..color = ink,
        );
      }
      for (var i = 0; i < 4; i++) {
        canvas.drawCircle(
          ui.Offset(70 + i * 22.0, 150),
          7,
          ui.Paint()..color = ink,
        );
      }
    case 1:
      final p = ui.Path()
        ..moveTo(102, 84)
        ..lineTo(124, 84)
        ..lineTo(118, 170)
        ..lineTo(108, 170)
        ..close();
      canvas.drawPath(p, ui.Paint()..color = ink);
      canvas.drawRect(
        const ui.Rect.fromLTWH(98, 76, 30, 9),
        ui.Paint()..color = const ui.Color(0xFFD9A441),
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(70, 168, 86, 6),
        ui.Paint()..color = ink,
      );
    case 2:
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 4; c++) {
          canvas.drawCircle(
            ui.Offset(66 + c * 24.0 + (r.isOdd ? 12 : 0), 90 + r * 26.0),
            6,
            ui.Paint()..color = ink,
          );
        }
      }
    case 3:
      final stem = ui.Path()
        ..moveTo(102, 188)
        ..quadraticBezierTo(98, 140, 108, 90);
      canvas.drawPath(stem, stroke(3, const ui.Color(0xFF6B8F5E)));
      for (var i = 0; i < 4; i++) {
        final y = 168 - i * 22.0;
        canvas.drawOval(
          ui.Rect.fromLTWH(106, y - 6, 24, 11),
          ui.Paint()..color = const ui.Color(0xFF6B8F5E),
        );
        canvas.drawOval(
          ui.Rect.fromLTWH(78, y - 14, 24, 11),
          ui.Paint()..color = const ui.Color(0xFF86A874),
        );
      }
    case 4:
      final sail = ui.Path()
        ..moveTo(102, 90)
        ..lineTo(132, 150)
        ..lineTo(102, 150)
        ..close();
      canvas.drawPath(sail, ui.Paint()..color = ink);
      canvas.drawRect(
        const ui.Rect.fromLTWH(78, 152, 76, 8),
        ui.Paint()..color = const ui.Color(0xFF5B6FA8),
      );
      canvas.drawRect(
        const ui.Rect.fromLTWH(46, 176, 112, 6),
        ui.Paint()..color = const ui.Color(0xFF5B6FA8),
      );
    default:
      for (var i = 0; i < 5; i++) {
        final cx = 70 + (i % 3) * 30.0;
        final cy = 100 + (i ~/ 3) * 44.0 + (i % 2) * 12;
        final p = ui.Path();
        for (var k = 0; k < 10; k++) {
          final r = k.isEven ? 11.0 : 4.6;
          final a = -math.pi / 2 + k * math.pi / 5;
          final pt = ui.Offset(cx + r * math.cos(a), cy + r * math.sin(a));
          k == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
        }
        canvas.drawPath(p..close(), ui.Paint()..color = ink);
      }
  }
  // A glossy highlight.
  canvas.drawRRect(
    ui.RRect.fromRectAndRadius(
      const ui.Rect.fromLTWH(56, 76, 7, 100),
      const ui.Radius.circular(4),
    ),
    ui.Paint()..color = const ui.Color(0x66FFFFFF),
  );
  final image = await rec.endRecording().toImage(s.toInt(), s.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
