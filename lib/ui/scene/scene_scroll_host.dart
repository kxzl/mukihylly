import 'package:flutter/widgets.dart';

import 'scene_backdrop.dart';
import 'scene_diorama.dart';

/// A page with the scene behind it. It watches the page's vertical list and
/// hands its scroll offset to the scene, so the layers can slide. Only the
/// layers listen: the page below is not rebuilt by a scroll.
class SceneScrollHost extends StatefulWidget {
  const SceneScrollHost({super.key, required this.child, this.wash = 0});

  /// The page. It should be see-through where the scene is to show.
  final Widget child;

  /// Alpha of a flat paper wash over the scene (see [SceneBackdrop.wash]).
  final double wash;

  @override
  State<SceneScrollHost> createState() => _SceneScrollHostState();
}

class _SceneScrollHostState extends State<SceneScrollHost> {
  final ValueNotifier<double> _scroll = ValueNotifier(0);

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0 &&
        notification.metrics.axis == Axis.vertical &&
        (notification is ScrollUpdateNotification ||
            notification is ScrollEndNotification)) {
      _scroll.value = SceneDiorama.clampScroll(notification.metrics.pixels);
    }
    return false;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: SceneBackdrop(scroll: _scroll, wash: widget.wash),
        ),
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
      ],
    );
  }
}
