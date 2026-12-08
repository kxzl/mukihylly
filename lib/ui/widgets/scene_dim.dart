// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Lays the theme's flat scene dim colour over a scene picture (owner
/// decision Q25: every scene is dimmed in dark mode). It is one solid
/// coloured box on top of [child]: no Opacity, no blur, no layer. In light mode
/// that colour is clear and [child] is returned as it is.
class SceneDim extends StatelessWidget {
  const SceneDim({super.key, required this.child});

  /// The scene picture to dim.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dim = colors.sceneDim;
    if (dim.a == 0) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(child: ColoredBox(color: dim)),
        ),
      ],
    );
  }
}
