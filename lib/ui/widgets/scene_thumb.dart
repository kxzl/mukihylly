// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/app_settings.dart';
import '../../theme/app_theme.dart';
import '../../data/scene_art_source.dart';
import '../../models/scene_art.dart';
import '../pencil/pencil.dart';
import '../scene/scene_diorama.dart';
import 'scene_dim.dart';

/// The frame of a scene thumbnail, on the size of [SceneThumb]: [child] cut
/// out as a kit photo plate (scissor edge, pencil line, its own sliver; a
/// hard-edged clip, no shadow). [index] seeds the cut.
class SceneThumbFrame extends StatelessWidget {
  const SceneThumbFrame({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: SceneThumb.width,
      height: SceneThumb.height,
      child: PencilPhotoPlate(index: index, child: child),
    );
  }
}

/// A small preview of a scene, as a photo plate: the scene's own art (the
/// sky and its strips, the evening version in dark mode) drawn as a tiny
/// diorama, each picture decoded at the plate's size (art pass 2, N8).
/// Until the scene list has loaded, or for a scene with no art, it shows a
/// flat stand-in drawn from the scene's colours in [ScenePalettes], dimmed in
/// dark mode.
class SceneThumb extends StatelessWidget {
  const SceneThumb({super.key, required this.sceneId, required this.style});

  /// The scene id, as in the scene list.
  final String sceneId;

  /// For the flat stand-in: pencil scenes get a round accent (sun, pond),
  /// ink scenes a pointed one (spruce, rock).
  final SceneStyleSet style;

  static const double width = 56;
  static const double height = 40;

  @override
  Widget build(BuildContext context) {
    final bundle = DefaultAssetBundle.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SceneThumbFrame(
      index: pencilHashText(sceneId),
      child: FutureBuilder<Map<String, SceneArtSet>>(
        future: loadSceneArt(bundle),
        // Loaded already (Home has drawn its scene): art in the first frame.
        initialData: loadedSceneArt(bundle),
        builder: (context, snapshot) {
          final set = sceneArtOf(snapshot.data, sceneId);
          if (set == null) return _flat();
          return SizedBox(
            width: width,
            height: height,
            child: SceneDiorama(art: set.forBrightness(dark: dark)),
          );
        },
      ),
    );
  }

  Widget _flat() => SceneDim(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _ThumbPainter(ScenePalettes.of(sceneId), style),
        size: const Size(width, height),
      ),
    ),
  );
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
