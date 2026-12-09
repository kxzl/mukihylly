import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/pop_up.dart';
import '../../pencil/pencil.dart';

/// The easter egg of Not yet owned when the user owns every mug: a flat
/// trophy mug with a few sparkles, a congratulation and one of the quotes in
/// [Strings.allOwnedQuotes], picked at random once when the panel appears.
///
/// [random] makes the pick repeatable in a test.
class AllOwnedPanel extends StatefulWidget {
  const AllOwnedPanel({super.key, this.random});

  final math.Random? random;

  @override
  State<AllOwnedPanel> createState() => _AllOwnedPanelState();
}

class _AllOwnedPanelState extends State<AllOwnedPanel> {
  late final String _quote =
      Strings.allOwnedQuotes[(widget.random ?? math.Random()).nextInt(
        Strings.allOwnedQuotes.length,
      )];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = context.appColors;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: PencilCard(
          padding: const EdgeInsets.all(AppSpacing.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.m,
            children: [
              PopUp(
                child: ExcludeSemantics(
                  child: CustomPaint(
                    key: const ValueKey('all-owned-art'),
                    size: const Size(160, 140),
                    painter: TrophyMugPainter(
                      body: colors.primary,
                      handle: colors.pencil,
                      sparkle: colors.lamp,
                      heart: colors.heart,
                      outline: colors.pencil,
                    ),
                  ),
                ),
              ),
              PopUp(
                child: Text(
                  Strings.allOwnedTitle,
                  style: text.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              PopUp(
                child: Text(
                  _quote,
                  key: const ValueKey('all-owned-quote'),
                  style: text.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              PopUp(
                child: Text(
                  Strings.allOwned,
                  style: text.bodySmall?.copyWith(color: colors.inkSoft),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws a mug with a heart on it and four sparkles, in flat colours. No
/// gradients and no shadows. It paints once and never animates.
class TrophyMugPainter extends CustomPainter {
  const TrophyMugPainter({
    required this.body,
    required this.handle,
    required this.sparkle,
    required this.heart,
    required this.outline,
  });

  final Color body;
  final Color handle;
  final Color sparkle;
  final Color heart;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 160;
    canvas.save();
    canvas.scale(unit);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = outline;

    // The handle, behind the body.
    canvas.drawArc(
      const Rect.fromLTWH(98, 48, 42, 46),
      -math.pi / 2,
      math.pi,
      false,
      line
        ..strokeWidth = 7
        ..color = handle,
    );
    line
      ..strokeWidth = 4
      ..color = outline;

    // The body.
    final bodyRect = RRect.fromRectAndCorners(
      const Rect.fromLTWH(32, 36, 78, 84),
      bottomLeft: const Radius.circular(22),
      bottomRight: const Radius.circular(22),
      topLeft: const Radius.circular(6),
      topRight: const Radius.circular(6),
    );
    canvas.drawRRect(bodyRect, Paint()..color = body);
    canvas.drawRRect(bodyRect, line);

    // A heart on the body.
    canvas.drawPath(_heart(const Offset(71, 82), 15), Paint()..color = heart);

    // Sparkles.
    final glint = Paint()..color = sparkle;
    for (final (centre, radius) in const [
      (Offset(18, 28), 11.0),
      (Offset(128, 22), 9.0),
      (Offset(146, 108), 7.0),
      (Offset(14, 100), 6.0),
    ]) {
      canvas.drawPath(_sparkle(centre, radius), glint);
    }
    canvas.restore();
  }

  /// A four-pointed star.
  static Path _sparkle(Offset c, double r) {
    final inner = r * 0.3;
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 - math.pi / 2;
      final radius = i.isEven ? r : inner;
      final p = c + Offset(math.cos(angle), math.sin(angle)) * radius;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  /// A heart about [size] wide, centred on [c].
  static Path _heart(Offset c, double size) {
    final s = size / 15;
    return Path()
      ..moveTo(c.dx, c.dy + 14 * s)
      ..cubicTo(
        c.dx - 22 * s,
        c.dy - 2 * s,
        c.dx - 12 * s,
        c.dy - 18 * s,
        c.dx,
        c.dy - 6 * s,
      )
      ..cubicTo(
        c.dx + 12 * s,
        c.dy - 18 * s,
        c.dx + 22 * s,
        c.dy - 2 * s,
        c.dx,
        c.dy + 14 * s,
      )
      ..close();
  }

  @override
  bool shouldRepaint(TrophyMugPainter old) =>
      old.body != body ||
      old.handle != handle ||
      old.sparkle != sparkle ||
      old.heart != heart ||
      old.outline != outline;
}
