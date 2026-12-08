import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'motion_pose.dart';
import 'motion_pose_box.dart';
import 'motion_specs.dart';

const MotionPose _reducedPose = FadeInOutPose();

/// The soft paper tints of a sticky note (style guide section 3).
enum StickyTint { lamp, lavender, spruce, heart }

/// A toast as a sticky note: it flips down from its top edge, stays for
/// [hold], then peels off up and to the side. With reduced motion it fades in
/// and out over `AppMotion.fade` each.
///
/// Normally shown with [StickyNoteToast.show]. The widget itself can also sit
/// in any tree (a test, a custom overlay). It starts when it is built.
class StickyNoteToast extends StatefulWidget {
  const StickyNoteToast({
    super.key,
    required this.message,
    this.tint = StickyTint.lamp,
    this.tiltDegrees = 0,
    this.hold = MotionSpecs.noteHold,
    this.onDismissed,
    this.actionLabel,
    this.onAction,
  }) : assert((actionLabel == null) == (onAction == null));

  /// The text. It comes from `lib/strings.dart`, never a literal.
  final String message;

  /// Paper tint of the note.
  final StickyTint tint;

  /// Resting tilt, clamped to +/- `AppSticker.maxTiltDegrees`. Fixed per note,
  /// not random.
  final double tiltDegrees;

  /// How long the note stays after it has flipped down.
  final Duration hold;

  /// Called once, after the note has peeled off.
  final VoidCallback? onDismissed;

  /// The text of the one button on the note (from `lib/strings.dart`), or null
  /// for a note with no button. Comes with [onAction].
  final String? actionLabel;

  /// Called when the button is tapped; the note then peels off at once.
  final VoidCallback? onAction;

  /// Shows a note on the nearest [Overlay], near the bottom of the screen, so
  /// it never covers the app bar title or the picture at the top of a page. A
  /// note that is still showing in the same overlay is replaced. The note
  /// takes no touches, except that a note with an [actionLabel] and an
  /// [onAction] has one button that does.
  ///
  /// The note stays [hold] after it has flipped down. Without [hold] an info
  /// note stays `MotionSpecs.noteHold` (1.8 s), an [isError] note
  /// `MotionSpecs.noteHoldError` (4 s) and a note with a button
  /// `MotionSpecs.noteHoldUndo` (4 s).
  static StickyNoteToastHandle show(
    BuildContext context, {
    required String message,
    StickyTint tint = StickyTint.lamp,
    double tiltDegrees = 0,
    bool isError = false,
    Duration? hold,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final Duration holdFor =
        hold ??
        (onAction != null
            ? MotionSpecs.noteHoldUndo
            : isError
            ? MotionSpecs.noteHoldError
            : MotionSpecs.noteHold);
    final OverlayState overlay = Overlay.of(context);
    _shown[overlay]?._remove();
    final GlobalKey<StickyNoteToastState> key =
        GlobalKey<StickyNoteToastState>();
    late final StickyNoteToastHandle handle;
    final OverlayEntry entry = OverlayEntry(
      builder: (BuildContext context) {
        final EdgeInsets inset = MediaQuery.paddingOf(context);
        final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
        return Positioned(
          bottom:
              (keyboard > inset.bottom ? keyboard : inset.bottom) +
              AppSpacing.l,
          left: 0,
          right: 0,
          child: IgnorePointer(
            ignoring: onAction == null,
            child: Center(
              heightFactor: 1,
              child: StickyNoteToast(
                key: key,
                message: message,
                tint: tint,
                tiltDegrees: tiltDegrees,
                hold: holdFor,
                onDismissed: () => handle._remove(),
                actionLabel: actionLabel,
                onAction: onAction,
              ),
            ),
          ),
        );
      },
    );
    handle = StickyNoteToastHandle._(overlay, entry, key);
    _shown[overlay] = handle;
    overlay.insert(entry);
    return handle;
  }

  static final Expando<StickyNoteToastHandle> _shown =
      Expando<StickyNoteToastHandle>('StickyNoteToast');

  @override
  State<StickyNoteToast> createState() => StickyNoteToastState();
}

/// Lets the caller peel a shown note off early, or find out it is gone.
class StickyNoteToastHandle {
  StickyNoteToastHandle._(this._overlay, this._entry, this._key);

  final OverlayState _overlay;
  final OverlayEntry _entry;
  final GlobalKey<StickyNoteToastState> _key;
  bool _removed = false;

  /// True once the note has left the overlay.
  bool get isGone => _removed;

  /// Peels the note off now.
  void dismiss() {
    final StickyNoteToastState? state = _key.currentState;
    if (state == null) {
      _remove();
    } else {
      state.dismiss();
    }
  }

  void _remove() {
    if (_removed) return;
    _removed = true;
    if (identical(StickyNoteToast._shown[_overlay], this)) {
      StickyNoteToast._shown[_overlay] = null;
    }
    _entry.remove();
    _entry.dispose();
  }
}

/// State of [StickyNoteToast]. Public so a handle can call [dismiss].
class StickyNoteToastState extends State<StickyNoteToast>
    with SingleTickerProviderStateMixin {
  /// 0 to 1 is the flip down, 1 to 2 is the peel off.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    upperBound: 2,
  );
  Timer? _holdTimer;
  AppMotion _motion = AppMotion.standard;
  MotionPose _pose = _reducedPose;
  bool _started = false;
  bool _leaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = AppMotion.of(context);
    _pose = _motion.reduced
        ? _reducedPose
        : StickyNotePose(
            tilt: AppSticker.tilt(widget.tiltDegrees),
            inCurve: _motion.noteCurve,
          );
    if (_started) return;
    _started = true;
    _controller
        .animateTo(1, duration: _motion.noteIn, curve: Curves.linear)
        .whenComplete(_afterIn);
  }

  void _afterIn() {
    if (!mounted || _leaving) return;
    _holdTimer = Timer(widget.hold, dismiss);
  }

  void _action() {
    if (_leaving) return;
    widget.onAction?.call();
    dismiss();
  }

  /// Peels the note off now. Does nothing if it is already leaving.
  void dismiss() {
    if (_leaving || !mounted) return;
    _leaving = true;
    _holdTimer?.cancel();
    _controller
        .animateTo(2, duration: _motion.noteOut, curve: Curves.linear)
        .whenComplete(() {
          if (mounted) widget.onDismissed?.call();
        });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.appColors;
    final Color paper = switch (widget.tint) {
      StickyTint.lamp => colors.tintLamp,
      StickyTint.lavender => colors.tintLavender,
      StickyTint.spruce => colors.tintSpruce,
      StickyTint.heart => colors.tintHeart,
    };
    // A live region, so a screen reader reads the note out when it appears,
    // as it did for the snack bar this replaces.
    return Semantics(
      liveRegion: true,
      container: true,
      label: widget.message,
      child: MotionPoseBox(
        animation: _controller,
        pose: _pose,
        child: _Note(
          message: widget.message,
          paper: paper,
          ink: colors.inkFixed,
          tape: colors.tape,
          style: Theme.of(context).textTheme.labelLarge,
          actionLabel: widget.actionLabel,
          onAction: widget.onAction == null ? null : _action,
        ),
      ),
    );
  }
}

/// The paper of the note, with a strip of tape on top. Flat: solid fills.
class _Note extends StatelessWidget {
  const _Note({
    required this.message,
    required this.paper,
    required this.ink,
    required this.tape,
    required this.style,
    this.actionLabel,
    this.onAction,
  });

  static const double _width = 176;
  static const double _tapeWidth = 56;
  static const double _tapeHeight = 18;

  final String message;
  final Color paper;
  final Color ink;
  final Color tape;
  final TextStyle? style;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final String? label = actionLabel;
    final VoidCallback? action = onAction;
    // The message is read out by the live region around the note.
    final Widget text = ExcludeSemantics(
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: style?.copyWith(color: ink),
      ),
    );
    return SizedBox(
      width: _width,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              color: paper,
              borderRadius: AppSticker.noteRadius,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.m,
                AppSpacing.l,
                AppSpacing.m,
                // The button is a tap-sized box with its own air.
                label == null ? AppSpacing.m : AppSpacing.xs,
              ),
              child: label == null || action == null
                  ? Center(child: text)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // Only the button takes touches, not the paper.
                        IgnorePointer(child: text),
                        Align(
                          child: _NoteAction(
                            label: label,
                            onPressed: action,
                            ink: ink,
                            style: style,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          Positioned(
            top: -_tapeHeight / 2,
            child: SizedBox(
              width: _tapeWidth,
              height: _tapeHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tape,
                  borderRadius: const BorderRadius.all(Radius.circular(2)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The one button of a note: flat ink text with an underline, in a tap-sized
/// box. No fill, no shadow.
class _NoteAction extends StatelessWidget {
  const _NoteAction({
    required this.label,
    required this.onPressed,
    required this.ink,
    required this.style,
  });

  final String label;
  final VoidCallback onPressed;
  final Color ink;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: label,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppSizes.tap,
            minHeight: AppSizes.tap,
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: style?.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline,
                decorationColor: ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
