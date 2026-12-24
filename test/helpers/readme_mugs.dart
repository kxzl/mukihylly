import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:mukihylly/models/catalog.dart';

/// The invented collection of the README pictures: twelve mugs that do not
/// exist, in three series, each with a print drawn here. No real mug and no
/// Moomin art.

/// id, then the name in English, Norwegian, Swedish and Finnish, year, series.
const _mugs = [
  ('h0', 'Morning Ferry', 'Morgenferge', 'Morgonfärja', 'Aamulautta', 2019, 0),
  (
    'h1',
    'Rope and Anchor',
    'Tau og anker',
    'Rep och ankare',
    'Köysi ja ankkuri',
    2020,
    0,
  ),
  (
    'h2',
    'Lighthouse Keeper',
    'Fyrvokteren',
    'Fyrvaktaren',
    'Majakanvartija',
    2021,
    0,
  ),
  ('h3', 'Low Tide', 'Fjære sjø', 'Lågvatten', 'Laskuvesi', 2022, 0),
  (
    'h4',
    'Old Boathouse',
    'Det gamle naustet',
    'Gamla båthuset',
    'Vanha venevaja',
    2023,
    0,
  ),
  (
    'h5',
    'Last Boat Home',
    'Siste båt hjem',
    'Sista båten hem',
    'Viimeinen vene kotiin',
    2024,
    0,
  ),
  ('b0', 'Fern Path', 'Bregnestien', 'Ormbunksstigen', 'Saniaispolku', 2018, 1),
  ('b1', 'Cloudberry Bog', 'Multemyra', 'Hjortronmyren', 'Hillasuo', 2020, 1),
  ('b2', 'Spruce Shade', 'Granskyggen', 'Granskuggan', 'Kuusen varjo', 2022, 1),
  (
    'w0',
    'First Frost',
    'Første frost',
    'Första frosten',
    'Ensipakkanen',
    2021,
    2,
  ),
  ('w1', 'Snowy Hill', 'Snøbakken', 'Snöbacken', 'Luminen mäki', 2023, 2),
  ('w2', 'Lantern Night', 'Lyktekveld', 'Lyktkväll', 'Lyhtyilta', 2025, 2),
];

const _series = [
  ('Harbour Mornings', 'Havnemorgen', 'Hamnmorgon', 'Sataman aamut'),
  ('Forest Walks', 'Skogsturer', 'Skogsturer', 'Metsäretket'),
  ('Winter Days', 'Vinterdager', 'Vinterdagar', 'Talvipäivät'),
];

/// The English name of the series the pictures fill up.
const String readmeSeries = 'Harbour Mornings';

/// The ids of all the mugs, in the order of [drawReadmeMug].
final List<String> readmeMugIds = [for (final mug in _mugs) mug.$1];

Catalog readmeCatalog() => Catalog.fromJson({
  'version': 1,
  'mugs': [
    for (final (id, name, nb, sv, fi, year, series) in _mugs)
      {
        'id': id,
        'name': name,
        'name_nb': nb,
        'name_sv': sv,
        'name_fi': fi,
        'year': year,
        'series': _series[series].$1,
        'series_nb': _series[series].$2,
        'series_sv': _series[series].$3,
        'series_fi': _series[series].$4,
        'value_hint': {
          'low': 20 + (2025 - year) * 4,
          'high': 30 + (2025 - year) * 6,
          'currency': 'EUR',
        },
      },
  ],
});

const _ink = Color(0xFF4A4458);
const _paper = Color(0xFFFBF8F0);
const _cream = Color(0xFFFAF3E2);
const _red = Color(0xFFC5513F);
const _gold = Color(0xFFE3AC45);
const _navy = Color(0xFF34466F);

const _glazes = {
  'h0': Color(0xFFF7DDB0),
  'h1': Color(0xFFC9604D),
  'h2': Color(0xFF9CC3CF),
  'h3': Color(0xFFF3E3C2),
  'h4': Color(0xFF6FA3A0),
  'h5': Color(0xFF3E5180),
  'b0': Color(0xFFDDE6C4),
  'b1': Color(0xFFFAF3E2),
  'b2': Color(0xFF47705A),
  'w0': Color(0xFFC9DCEA),
  'w1': Color(0xFFE9B8B0),
  'w2': Color(0xFF6A4F7C),
};

/// The mug's body, on a 256 by 256 sheet.
const _body = Rect.fromLTWH(46, 54, 112, 146);

/// A 512 px PNG of the invented mug [id]. With [cutout] it has the paper
/// margin and the flat shadow of a catalog picture; without, it is the mug
/// alone, as the camera cuts it out.
Future<Uint8List> drawReadmeMug(String id, {bool cutout = true}) =>
    _picture(512, 512, (canvas) {
      canvas.scale(2);
      _mug(canvas, id, cutout: cutout);
    });

/// What the camera of a 360 x 780 phone sees: the mug [id] on a table by a
/// wall, where the app draws its outline.
Future<Uint8List> drawReadmeTable(String id) => _picture(720, 1560, (canvas) {
  const wood = Color(0xFF8A6442);
  canvas
    ..scale(2)
    ..drawColor(const Color(0xFFD8CDB8), BlendMode.src)
    ..drawRect(
      const Rect.fromLTWH(0, 410, 360, 370),
      _fill(const Color(0xFFB98B5E)),
    )
    ..drawRect(const Rect.fromLTWH(0, 410, 360, 5), _fill(wood));
  for (final y in [500.0, 590.0, 700.0]) {
    canvas.drawLine(
      Offset(0, y),
      Offset(360, y - 6),
      _line(2, wood.withValues(alpha: 0.35)),
    );
  }
  canvas
    ..drawOval(
      const Rect.fromLTWH(28, 456, 270, 34),
      _fill(const Color(0x40000000)),
    )
    ..translate(-49, 106)
    ..scale(1.85);
  _mug(canvas, id, cutout: false);
});

Future<Uint8List> _picture(
  int width,
  int height,
  void Function(Canvas canvas) paint,
) async {
  final recorder = PictureRecorder();
  paint(Canvas(recorder));
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// The mug [id], on a 256 by 256 sheet.
void _mug(Canvas canvas, String id, {required bool cutout}) {
  final glaze = _glazes[id]!;
  final body = RRect.fromRectAndCorners(
    _body,
    topLeft: const Radius.circular(6),
    topRight: const Radius.circular(6),
    bottomLeft: const Radius.circular(26),
    bottomRight: const Radius.circular(26),
  );
  final handle = Path()
    ..moveTo(156, 84)
    ..cubicTo(204, 74, 214, 146, 152, 166);
  final whole = Path()
    ..addRRect(body)
    ..addPath(handle, Offset.zero);
  if (cutout) {
    canvas
      ..save()
      ..translate(7, 9)
      ..drawPath(whole, _line(22, const Color(0x30000000)))
      ..drawRRect(body, _fill(const Color(0x30000000)))
      ..restore()
      ..drawPath(whole, _line(26, _ink))
      ..drawRRect(body.inflate(12), _fill(_ink))
      ..drawPath(whole, _line(23, _paper))
      ..drawRRect(body.inflate(10.5), _fill(_paper));
  }
  canvas
    ..drawPath(handle, _line(15, _ink))
    ..drawPath(handle, _line(11.5, glaze))
    ..drawRRect(body, _fill(glaze))
    ..save()
    ..clipRRect(body);
  _print(canvas, id);
  // The dark side of the mug, and the light on the other.
  canvas
    ..drawRect(
      _body,
      Paint()
        ..shader = Gradient.linear(const Offset(104, 0), const Offset(158, 0), [
          const Color(0x006B6478),
          const Color(0x556B6478),
        ]),
    )
    ..drawRRect(
      RRect.fromLTRBR(55, 78, 61, 176, const Radius.circular(3)),
      _fill(const Color(0x88FFFFFF)),
    )
    ..restore()
    ..drawOval(
      const Rect.fromLTWH(48, 51, 108, 14),
      _fill(Color.lerp(glaze, const Color(0xFF6B6478), 0.4)!),
    )
    ..drawOval(const Rect.fromLTWH(47, 50, 110, 15), _line(2, _ink))
    ..drawRRect(body, _line(2.4, _ink));
}

Paint _fill(Color color) => Paint()..color = color;

Paint _line(double width, Color color) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round
  ..color = color;

Path _shape(List<(double, double)> points) =>
    Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], true);

/// A shape with a thin pencil line round it.
void _draw(Canvas canvas, Path path, Color color) => canvas
  ..drawPath(path, _fill(color))
  ..drawPath(path, _line(1.5, _ink));

void _waves(Canvas canvas, double top, Color color) {
  final path = Path()..moveTo(40, top);
  for (var x = 40.0; x < 170; x += 16) {
    path.quadraticBezierTo(x + 8, top - 7, x + 16, top);
  }
  _draw(
    canvas,
    path
      ..lineTo(170, 210)
      ..lineTo(40, 210)
      ..close(),
    color,
  );
}

void _star(Canvas canvas, Offset at, double size, Color color) {
  final path = Path();
  for (var k = 0; k < 10; k++) {
    final r = k.isEven ? size : size * 0.42;
    final a = -math.pi / 2 + k * math.pi / 5;
    final p = at + Offset(r * math.cos(a), r * math.sin(a));
    k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  canvas.drawPath(path..close(), _fill(color));
}

void _spruce(Canvas canvas, double x, double foot, double size, Color color) {
  canvas.drawRect(
    Rect.fromLTWH(x - 2, foot - 4, 4, 8),
    _fill(const Color(0xFF7A583B)),
  );
  for (var i = 0; i < 3; i++) {
    final y = foot - 2 - i * size * 0.27;
    final w = size * (0.36 - i * 0.08);
    _draw(
      canvas,
      _shape([(x - w, y), (x + w, y), (x, y - size * 0.46)]),
      color,
    );
  }
}

void _print(Canvas canvas, String id) {
  switch (id) {
    case 'h0':
      canvas.drawCircle(const Offset(128, 98), 15, _fill(_gold));
      _draw(
        canvas,
        _shape([(62, 138), (142, 138), (132, 160), (72, 160)]),
        _red,
      );
      _draw(
        canvas,
        Path()..addRect(const Rect.fromLTWH(74, 120, 50, 18)),
        _paper,
      );
      _draw(
        canvas,
        Path()..addRect(const Rect.fromLTWH(88, 104, 12, 16)),
        _navy,
      );
      for (final x in [80.0, 92.0, 104.0]) {
        canvas.drawRect(Rect.fromLTWH(x, 126, 7, 6), _fill(_navy));
      }
      _waves(canvas, 160, const Color(0xFF6C9DB3));
    case 'h1':
      final anchor = Path()
        ..moveTo(102, 98)
        ..lineTo(102, 160)
        ..moveTo(86, 112)
        ..lineTo(118, 112)
        ..moveTo(74, 138)
        ..quadraticBezierTo(78, 162, 102, 164)
        ..quadraticBezierTo(126, 162, 130, 138);
      canvas
        ..drawPath(anchor, _line(8, _cream))
        ..drawCircle(const Offset(102, 91), 7, _line(5, _cream));
      for (var x = 42.0; x < 166; x += 11) {
        for (final y in [76.0, 182.0]) {
          canvas.drawLine(
            Offset(x, y + 4),
            Offset(x + 8, y - 4),
            _line(5, _gold),
          );
        }
      }
    case 'h2':
      canvas.drawPath(
        _shape([(104, 92), (46, 74), (46, 104)]),
        _fill(const Color(0x99FBEFB8)),
      );
      _waves(canvas, 176, const Color(0xFF5F8CA6));
      _draw(
        canvas,
        _shape([(94, 102), (118, 102), (124, 178), (88, 178)]),
        _paper,
      );
      for (final (y, w) in [(116.0, 26.0), (144.0, 30.0)]) {
        canvas.drawRect(Rect.fromLTWH(106 - w / 2, y, w, 13), _fill(_red));
      }
      _draw(
        canvas,
        Path()..addRect(const Rect.fromLTWH(97, 86, 18, 16)),
        _gold,
      );
      _draw(canvas, _shape([(93, 86), (119, 86), (106, 73)]), _red);
      _draw(
        canvas,
        Path()..addOval(const Rect.fromLTWH(72, 170, 70, 26)),
        const Color(0xFF8B8794),
      );
    case 'h3':
      _waves(canvas, 164, const Color(0xFF8FBFC4));
      _star(canvas, const Offset(82, 104), 18, _red);
      _star(canvas, const Offset(130, 138), 12, _gold);
      final shell = Path()
        ..moveTo(126, 112)
        ..lineTo(110, 92)
        ..quadraticBezierTo(126, 74, 142, 92)
        ..close();
      _draw(canvas, shell, const Color(0xFFE9B8B0));
      for (final x in [118.0, 126.0, 134.0]) {
        canvas.drawLine(
          const Offset(126, 111),
          Offset(x, 86),
          _line(1.3, _ink),
        );
      }
      for (final p in const [
        Offset(70, 140),
        Offset(94, 146),
        Offset(106, 128),
      ]) {
        canvas.drawCircle(p, 3, _fill(const Color(0xFFB59A6E)));
      }
    case 'h4':
      _draw(
        canvas,
        Path()..addRect(const Rect.fromLTWH(74, 118, 56, 48)),
        _red,
      );
      _draw(canvas, _shape([(66, 120), (138, 120), (102, 88)]), _navy);
      _draw(
        canvas,
        Path()..addRect(const Rect.fromLTWH(90, 136, 24, 30)),
        _cream,
      );
      canvas
        ..drawLine(
          const Offset(102, 136),
          const Offset(102, 166),
          _line(1.5, _ink),
        )
        ..drawLine(
          const Offset(80, 164),
          const Offset(80, 190),
          _line(5, const Color(0xFF7A583B)),
        )
        ..drawLine(
          const Offset(124, 164),
          const Offset(124, 190),
          _line(5, const Color(0xFF7A583B)),
        );
      _waves(canvas, 178, const Color(0xFFBFDCDD));
    case 'h5':
      canvas.drawCircle(
        const Offset(130, 92),
        13,
        _fill(const Color(0xFFFBEFB8)),
      );
      for (final p in const [Offset(76, 84), Offset(96, 74), Offset(70, 112)]) {
        _star(canvas, p, 5, const Color(0xFFFBEFB8));
      }
      _draw(canvas, _shape([(100, 98), (100, 146), (70, 146)]), _paper);
      _draw(canvas, _shape([(106, 108), (106, 146), (128, 146)]), _red);
      _draw(
        canvas,
        _shape([(68, 150), (136, 150), (124, 168), (80, 168)]),
        _gold,
      );
      _waves(canvas, 168, const Color(0xFF6C8FBF));
    case 'b0':
      for (final (x, foot, size) in [
        (78.0, 196.0, 90.0),
        (124.0, 200.0, 112.0),
      ]) {
        final green = x < 100
            ? const Color(0xFF7FA05C)
            : const Color(0xFF4F7D4E);
        canvas.drawLine(
          Offset(x, foot),
          Offset(x + 6, foot - size),
          _line(2.6, green),
        );
        for (var i = 0; i < 8; i++) {
          final y = foot - 12 - i * size / 9;
          final w = 22 - i * 2.2;
          final at = x + 6 * (foot - y) / size;
          canvas
            ..drawLine(Offset(at, y), Offset(at - w, y - 9), _line(5, green))
            ..drawLine(Offset(at, y), Offset(at + w, y - 9), _line(5, green));
        }
      }
    case 'b1':
      for (final (x, y) in [(78.0, 104.0), (124.0, 122.0), (88.0, 158.0)]) {
        for (final a in [-0.6, 0.6]) {
          canvas
            ..save()
            ..translate(x, y + 10)
            ..rotate(a)
            ..drawOval(
              const Rect.fromLTWH(-7, 2, 14, 24),
              _fill(const Color(0xFF7FA05C)),
            )
            ..restore();
        }
        for (final o in const [
          Offset(-7, 2),
          Offset(7, 2),
          Offset(0, 8),
          Offset(0, -6),
          Offset(0, 1), //
        ]) {
          canvas
            ..drawCircle(Offset(x, y) + o, 7, _fill(const Color(0xFFE8963F)))
            ..drawCircle(
              Offset(x, y) + o,
              7,
              _line(1.2, const Color(0xFFB4672A)),
            );
        }
      }
    case 'b2':
      _spruce(canvas, 74, 176, 74, const Color(0xFF7FA07A));
      _spruce(canvas, 132, 172, 66, const Color(0xFF7FA07A));
      _spruce(canvas, 102, 188, 104, const Color(0xFFB9CDA0));
    case 'w0':
      for (final (x, y, r) in [
        (80.0, 100.0, 19.0),
        (128.0, 122.0, 15.0),
        (90.0, 160.0, 14.0),
        (134.0, 172.0, 9.0),
        (120.0, 84.0, 8.0),
      ]) {
        for (var k = 0; k < 6; k++) {
          final a = k * math.pi / 3;
          final d = Offset(math.sin(a), -math.cos(a));
          final n = Offset(-d.dy, d.dx);
          final c = Offset(x, y);
          final white = _line(r > 12 ? 3 : 2.2, _paper);
          canvas.drawLine(c, c + d * r, white);
          for (final s in [-1.0, 1.0]) {
            canvas.drawLine(
              c + d * (r * 0.55),
              c + d * (r * 0.85) + n * (s * r * 0.3),
              white,
            );
          }
        }
      }
    case 'w1':
      _draw(
        canvas,
        Path()
          ..moveTo(40, 172)
          ..quadraticBezierTo(96, 112, 170, 150)
          ..lineTo(170, 210)
          ..lineTo(40, 210)
          ..close(),
        _paper,
      );
      _spruce(canvas, 72, 152, 48, const Color(0xFF5F8A6B));
      _draw(
        canvas,
        Path()..addRect(const Rect.fromLTWH(104, 112, 34, 24)),
        _red,
      );
      _draw(canvas, _shape([(98, 114), (144, 114), (121, 94)]), _paper);
      canvas.drawRect(const Rect.fromLTWH(115, 119, 12, 11), _fill(_gold));
      for (final p in const [
        Offset(66, 84),
        Offset(92, 92),
        Offset(118, 78),
        Offset(142, 88),
        Offset(80, 178), //
      ]) {
        canvas.drawCircle(
          p,
          3,
          _fill(p.dy > 150 ? const Color(0xFFD9E4EA) : _paper),
        );
      }
    case 'w2':
      canvas.drawCircle(
        const Offset(102, 136),
        38,
        _fill(const Color(0x44FBEFB8)),
      );
      _draw(
        canvas,
        _shape([(86, 112), (118, 112), (124, 164), (80, 164)]),
        const Color(0xFFFBE39A),
      );
      _draw(canvas, _shape([(82, 112), (122, 112), (102, 94)]), _navy);
      _draw(
        canvas,
        Path()..addRect(const Rect.fromLTWH(76, 164, 52, 8)),
        _navy,
      );
      canvas.drawCircle(const Offset(102, 88), 6, _line(2.4, _cream));
      _draw(
        canvas,
        Path()
          ..moveTo(102, 126)
          ..quadraticBezierTo(114, 146, 102, 156)
          ..quadraticBezierTo(90, 146, 102, 126),
        const Color(0xFFE8863F),
      );
      for (final p in const [
        Offset(66, 88),
        Offset(138, 92),
        Offset(64, 180),
        Offset(142, 184),
      ]) {
        _star(canvas, p, 6, const Color(0xFFFBEFB8));
      }
  }
}
