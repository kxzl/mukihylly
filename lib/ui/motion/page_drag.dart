import 'package:flutter/gestures.dart';

import '../../theme/app_theme.dart';

/// A sideways drag that turns a page, and is hard to start by accident
/// ([PageDrag]). It claims the finger only once it moved `PageDrag.slop`
/// sideways and clearly level; a scroll, a tap or a long press under the same
/// finger is recognised first. A finger that rested, or that first went up or
/// down, never starts it. One finger only.
///
/// A finger that stopped a turning page ([holding]) may rest first. Until it
/// moves far enough it is still a tap, a long press or a scroll like any other.
class PageDragRecognizer extends HorizontalDragGestureRecognizer {
  PageDragRecognizer({super.debugOwner})
    : super(
        supportedDevices: const {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.invertedStylus,
          PointerDeviceKind.mouse,
        },
      ) {
    // Alone in the arena (a page too short to scroll) it wins at the touch,
    // and must still wait for the travel.
    onlyAcceptDragOnThreshold = true;
  }

  /// Whether a finger may start at this place of the page.
  bool Function(Offset local) canStart = (_) => true;

  /// Whether a turning page is held: then a rest first is no accident.
  bool Function() holding = () => false;

  /// True when the system took the finger away (its Back gesture), as of the
  /// last `onEnd`.
  bool cancelled = false;

  int? _finger;
  Offset _from = Offset.zero;
  Offset _moved = Offset.zero;
  Duration _at = Duration.zero;
  bool _other = false;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      _finger == null &&
      canStart(event.localPosition) &&
      super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _finger = event.pointer;
    _from = event.position;
    _moved = Offset.zero;
    _at = event.timeStamp;
    _other = false;
    cancelled = false;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) cancelled = true;
    if (event is PointerMoveEvent) {
      final rested =
          _moved.dx.abs() < PageDrag.slop &&
          event.timeStamp - _at > PageDrag.rest &&
          !holding();
      _moved = event.position - _from;
      final dx = _moved.dx.abs(), dy = _moved.dy.abs();
      if (rested || (dy > kTouchSlop && dx < dy * PageDrag.level)) {
        _other = true;
      }
    }
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      !_other &&
      _moved.dx.abs() >= PageDrag.slop &&
      _moved.dx.abs() >= _moved.dy.abs() * PageDrag.level;

  @override
  void didStopTrackingLastPointer(int pointer) {
    super.didStopTrackingLastPointer(pointer);
    _finger = null;
  }

  @override
  String get debugDescription => 'page drag';
}
