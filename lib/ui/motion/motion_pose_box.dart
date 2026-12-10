import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'motion_pose.dart';

/// How a [MotionPoseBox] treats its child.
enum MotionPoseMode {
  /// The child is painted as it is, with no layer. The animation is ignored.
  rest,

  /// The child is not painted yet (it waits for its turn) but it is laid out
  /// and takes touches.
  hidden,

  /// The child follows the pose.
  play,
}

/// Paints [child] through a [MotionPose], driven by [animation].
///
/// Only transform and opacity change. Layout never does: the animation marks
/// the box for paint, not for layout or build, and the pose writes into one
/// matrix that lives as long as the render object. The child is wrapped in a
/// [RepaintBoundary], so the framework records it once and each frame only
/// moves the layer. Impeller keeps no raster cache, though: it draws the
/// recorded child again on every frame, at the new scale. A caller that moves
/// a heavy child (a row of text) puts a `SnapshotWidget` around it for the
/// time it plays, as `StandUp(snapshot: true)` does.
///
/// Touches follow the transform, and a box that has not started yet still
/// takes touches: motion never blocks input.
class MotionPoseBox extends SingleChildRenderObjectWidget {
  MotionPoseBox({
    super.key,
    required this.animation,
    required this.pose,
    this.mode = MotionPoseMode.play,
    this.hitAtRest = false,
    required Widget child,
  }) : super(child: RepaintBoundary(child: child));

  final Animation<double> animation;
  final MotionPose pose;
  final MotionPoseMode mode;

  /// True: touches land where the child rests, not where the pose has moved
  /// it (a pop-up piece that lies flat still takes a tap on its standing
  /// rect), and `localToGlobal` reports the resting rect too.
  final bool hitAtRest;

  @override
  RenderMotionPoseBox createRenderObject(BuildContext context) {
    return RenderMotionPoseBox(
      animation: animation,
      pose: pose,
      mode: mode,
      hitAtRest: hitAtRest,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderMotionPoseBox renderObject,
  ) {
    renderObject
      ..animation = animation
      ..pose = pose
      ..mode = mode
      ..hitAtRest = hitAtRest;
  }
}

/// The render object behind [MotionPoseBox].
class RenderMotionPoseBox extends RenderProxyBox {
  RenderMotionPoseBox({
    required this._animation,
    required this._pose,
    required this._mode,
    this.hitAtRest = false,
  });

  /// See [MotionPoseBox.hitAtRest].
  bool hitAtRest;

  final Matrix4 _matrix = Matrix4.identity();
  final LayerHandle<OpacityLayer> _opacityLayer = LayerHandle<OpacityLayer>();
  final LayerHandle<TransformLayer> _transformLayer =
      LayerHandle<TransformLayer>();
  bool _hasTransform = false;

  Animation<double> _animation;
  Animation<double> get animation => _animation;
  set animation(Animation<double> value) {
    if (identical(value, _animation)) return;
    if (attached) _animation.removeListener(markNeedsPaint);
    _animation = value;
    if (attached) _animation.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  MotionPose _pose;
  MotionPose get pose => _pose;
  set pose(MotionPose value) {
    if (identical(value, _pose)) return;
    _pose = value;
    markNeedsPaint();
  }

  MotionPoseMode _mode;
  MotionPoseMode get mode => _mode;
  set mode(MotionPoseMode value) {
    if (value == _mode) return;
    _mode = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  /// A box that is playing or waiting repaints alone: each tick redraws this
  /// box and its layers, not the page or the overlay above it. At rest it is
  /// part of its parent again.
  @override
  bool get isRepaintBoundary => child != null && _mode != MotionPoseMode.rest;

  @override
  bool get alwaysNeedsCompositing =>
      child != null && _mode != MotionPoseMode.rest;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _opacityLayer.layer = null;
    _transformLayer.layer = null;
    super.dispose();
  }

  /// Fills [_matrix] for the current animation value. Returns false when the
  /// child is untouched by the transform.
  bool _updateMatrix() {
    if (_mode != MotionPoseMode.play) return _hasTransform = false;
    _matrix.setIdentity();
    return _hasTransform = _pose.writeTransform(
      _matrix,
      _animation.value,
      size,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final RenderBox? c = child;
    if (c == null) return;
    if (_mode == MotionPoseMode.rest) {
      _opacityLayer.layer = null;
      _transformLayer.layer = null;
      context.paintChild(c, offset);
      return;
    }
    final double opacity = _mode == MotionPoseMode.hidden
        ? 0
        : _pose.opacityAt(_animation.value);
    if (opacity <= 0) {
      _opacityLayer.layer = null;
      _transformLayer.layer = null;
      return;
    }
    _updateMatrix();
    if (opacity >= 1) {
      _opacityLayer.layer = null;
      _paintTransformed(context, offset);
    } else {
      _opacityLayer.layer = context.pushOpacity(
        offset,
        (opacity * 255).round(),
        _paintTransformed,
        oldLayer: _opacityLayer.layer,
      );
    }
  }

  void _paintTransformed(PaintingContext context, Offset offset) {
    if (_hasTransform) {
      _transformLayer.layer = context.pushTransform(
        needsCompositing,
        offset,
        _matrix,
        _paintChild,
        oldLayer: _transformLayer.layer,
      );
    } else {
      _transformLayer.layer = null;
      _paintChild(context, offset);
    }
  }

  void _paintChild(PaintingContext context, Offset offset) {
    context.paintChild(child!, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final RenderBox? c = child;
    if (c == null) return false;
    if (hitAtRest) return c.hitTest(result, position: position);
    _updateMatrix();
    return result.addWithPaintTransform(
      transform: _hasTransform ? _matrix : null,
      position: position,
      hitTest: (BoxHitTestResult result, Offset position) {
        return c.hitTest(result, position: position);
      },
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    // With [hitAtRest] the geometry is the resting rect for everyone: a Hero
    // that flies back to a piece lying flat lands where it will stand.
    if (!hitAtRest && _updateMatrix()) transform.multiply(_matrix);
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(EnumProperty<MotionPoseMode>('mode', _mode));
    properties.add(DiagnosticsProperty<MotionPose>('pose', _pose));
  }
}
