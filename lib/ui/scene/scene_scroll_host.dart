import 'package:flutter/widgets.dart';

import '../scene_scope.dart';
import 'scene_backdrop.dart';
import 'scene_diorama.dart';

/// A page with the scene behind it. It watches the page's vertical list and
/// hands its scroll offset to the scene, so the layers can slide. Only the
/// layers listen: the page below is not rebuilt by a scroll.
///
/// The offset is also kept in the [SceneSession] (`scroll`), so a page
/// pushed over this one can draw the scene where it stands.
class SceneScrollHost extends StatefulWidget {
  const SceneScrollHost({super.key, required this.child});

  /// The page. It should be see-through where the scene is to show.
  final Widget child;

  @override
  State<SceneScrollHost> createState() => _SceneScrollHostState();
}

class _SceneScrollHostState extends State<SceneScrollHost> {
  final ValueNotifier<double> _scroll = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    // A new list stands at the top.
    context.getInheritedWidgetOfExactType<SceneScope>()?.session.scroll = 0;
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0 &&
        notification.metrics.axis == Axis.vertical &&
        (notification is ScrollUpdateNotification ||
            notification is ScrollEndNotification)) {
      final at = SceneDiorama.clampScroll(notification.metrics.pixels);
      _scroll.value = at;
      context.getInheritedWidgetOfExactType<SceneScope>()?.session.scroll = at;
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
        Positioned.fill(child: SceneBackdrop(scroll: _scroll)),
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
      ],
    );
  }
}
