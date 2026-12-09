// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/app_settings.dart';
import '../../theme/app_theme.dart';
import 'scene_dim.dart';

/// The frame of a scene thumbnail: a pencil line round [child], on the size of
/// [SceneThumb]. A flat border, no clip and no shadow.
class SceneThumbFrame extends StatelessWidget {
  const SceneThumbFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: SceneThumb.width,
      height: SceneThumb.height,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: context.pencil.colors.ink, width: 1.4),
        ),
        child: child,
      ),
    );
  }
}

/// A small flat preview of a scene, in a pencil frame: sky, ground and one accent, drawn in code
/// from the scene's colours in [ScenePalettes]. It stands in until the scene
/// pictures are bundled, and is dimmed in dark mode like the real pictures.
class SceneThumb extends StatelessWidget {
  const SceneThumb({super.key, required this.sceneId, required this.style});

  /// The scene id, as in the scene list.
  final String sceneId;

  /// Pencil scenes get a round accent (sun, pond), ink scenes a pointed one
  /// (spruce, rock).
  final SceneStyleSet style;

  static const double width = 56;
  static const double height = 40;

  @override
  Widget build(BuildContext context) {
    return SceneThumbFrame(
      child: SceneDim(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _ThumbPainter(ScenePalettes.of(sceneId), style),
            size: const Size(width, height),
          ),
        ),
      ),
    );
  }
}

class _ThumbPainter extends CustomPainter {
  const _ThumbPainter(this.palette, this.style);

  final ScenePalette palette;
  final SceneStyleSet style;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..isAntiAlias = true;
    canvas.drawRect(Offset.zero & size, fill..color = palette.sky);
    final horizon = size.height * 0.6;
    canvas.drawRect(
      Rect.fromLTWH(0, horizon, size.width, size.height - horizon),
      fill..color = palette.ground,
    );
    fill.color = palette.accent;
    if (style == SceneStyleSet.ink) {
      final base = size.width * 0.22;
      canvas.drawPath(
        Path()
          ..moveTo(size.width * 0.5, size.height * 0.2)
          ..lineTo(size.width * 0.5 + base, horizon)
          ..lineTo(size.width * 0.5 - base, horizon)
          ..close(),
        fill,
      );
    } else {
      canvas.drawCircle(
        Offset(size.width * 0.7, size.height * 0.32),
        size.height * 0.16,
        fill,
      );
    }
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      old.palette != palette || old.style != style;
}
