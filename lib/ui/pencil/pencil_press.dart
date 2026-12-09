// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'pencil_cache.dart';

/// Builds a pressable kit piece from the press animation (0 at rest, 1
/// lifted), whether the piece may move (false under reduced motion) and
/// whether it has keyboard focus.
typedef PencilPressBuilder = Widget Function(
  BuildContext context,
  Animation<double> press,
  bool lift,
  bool focused,
);

/// Press-and-lift for every tappable cut-out (research: popup animation):
/// on pointer down the piece rises [AppMotion.pressLift] and its paper-edge
/// sliver grows by [AppMotion.pressSliverGrow] over `AppMotion.press`; on
/// release it springs back with one small overshoot over
/// `AppMotion.pressRelease`. Transform and one flat path only, under 300 ms,
/// never blocking the tap. Reduced motion: no lift, the sliver jumps.
///
/// Also gives the piece keyboard focus and activation (Enter, Space), and
/// the button semantics. A null [onTap] disables it.
class PencilPressable extends StatefulWidget {
  const PencilPressable({
    super.key,
    required this.onTap,
    required this.builder,
    this.child,
    this.semanticLabel,
    this.selected,
    this.toggled,
    this.button = true,
    this.focusNode,
    this.autofocus = false,
  });

  final VoidCallback? onTap;
  final PencilPressBuilder builder;

  /// Passed through to [builder] untouched (for const content).
  final Widget? child;

  /// What a screen reader says. Without it the label comes from the text
  /// inside.
  final String? semanticLabel;
  final bool? selected;
  final bool? toggled;
  final bool button;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<PencilPressable> createState() => _PencilPressableState();
}

class _PencilPressableState extends State<PencilPressable>
    with SingleTickerProviderStateMixin {
  /// Below 0 is the small overshoot of the spring back.
  late final AnimationController _press = AnimationController(
    vsync: this,
    lowerBound: -0.25,
    value: 0,
  );
  bool _focused = false;

  bool get _enabled => widget.onTap != null;

  @override
  void reassemble() {
    super.reassemble();
    pencilReassemble();
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _down() {
    if (!_enabled) return;
    final m = context.appMotion;
    _press.animateTo(1, duration: m.press, curve: Curves.easeOut);
  }

  void _up() {
    final m = context.appMotion;
    _press.animateTo(0, duration: m.pressRelease, curve: m.pressReleaseCurve);
  }

  void _activate() {
    if (!_enabled) return;
    _press.value = 1;
    _up();
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final lift = !context.appMotion.reduced;
    return MergeSemantics(
      child: Semantics(
        button: widget.button,
        enabled: _enabled,
        selected: widget.selected,
        toggled: widget.toggled,
        label: widget.semanticLabel,
        child: FocusableActionDetector(
          enabled: _enabled,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          mouseCursor: _enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _activate();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: _enabled ? (_) => _down() : null,
            onTapUp: _enabled ? (_) => _up() : null,
            onTapCancel: _enabled ? _up : null,
            onTap: widget.onTap,
            // The press repaints only this piece, not the whole page.
            child: RepaintBoundary(
              child: widget.builder(context, _press, lift, _focused),
            ),
          ),
        ),
      ),
    );
  }
}

/// Moves [child] up with the press, like the paper under it.
class PencilLiftChild extends StatelessWidget {
  const PencilLiftChild({
    super.key,
    required this.press,
    required this.lift,
    required this.child,
  });

  final Animation<double> press;
  final bool lift;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!lift) return child;
    return AnimatedBuilder(
      animation: press,
      child: child,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, -AppMotion.pressLift * press.value),
        child: child,
      ),
    );
  }
}
