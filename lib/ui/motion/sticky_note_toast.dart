import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../book/book_tabs.dart';
import '../pencil/pencil_widgets.dart';
import 'motion_pose.dart';
import 'motion_pose_box.dart';
import 'motion_specs.dart';
import '../widgets/whole_name.dart';

const MotionPose _reducedPose = FadeInOutPose();

/// A toast slip rising out of the page stack and sinking back into it (plan,
/// "Toasts"): over `t` from 0 to 1 it comes up from
/// `PagesBookTokens.slipRise` of its own height below its place, with the
/// note's overshoot; over `t` from 1 to 2 it goes back down. It is only
/// hidden at the two ends: no fade, so no layer.
class SlipPose extends MotionPose {
  const SlipPose({this.inCurve = Curves.easeOut});

  /// Easing of the rise, `AppMotion.noteCurve`.
  final Curve inCurve;

  @override
  double opacityAt(double t) => t <= 0 || t >= 2 ? 0 : 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    if (t == 1) return false;
    final double gap = PagesBookTokens.slipRise * size.height;
    final double dy = t < 1
        ? gap * (1 - inCurve.transform(t))
        : gap * MotionSpecs.noteOutCurve.transform(t - 1);
    out.translateByDouble(0, dy, 0, 1);
    return true;
  }
}

/// The soft paper tints of a toast slip (style guide section 3).
enum StickyTint {
  lamp(PencilTint.lamp),
  lavender(PencilTint.lavender),
  spruce(PencilTint.spruce),
  heart(PencilTint.heart);

  const StickyTint(this.pencil);

  /// The same tint in the pencil kit.
  final PencilTint pencil;
}

/// What an error on a slip is about. Once that works after all, every error
/// about it is out of date ([StickyNoteToast.settle]).
enum SlipTopic {
  /// Saving what the user marks.
  save,

  /// A copy made by hand.
  copy,

  /// The automatic copy.
  autoCopy,

  /// Bringing mugs back, from a copy or kept aside.
  restore,
}

/// An error that was printed under a slip.
typedef _Warning = ({String text, SlipTopic? about});

/// A toast as a paper slip (flat note paper in the tint, the dimmed tint at
/// night, a pencil outline, no tape): it rises out of the page stack, stays
/// for [hold], then sinks back into it. With reduced motion it fades in and
/// out over `AppMotion.fade` each. The message is printed flat on the slip;
/// the one button is a small tab.
///
/// Normally shown with [StickyNoteToast.show]. The widget itself can also sit
/// in any tree (a test, a custom overlay). It starts when it is built.
class StickyNoteToast extends StatefulWidget {
  const StickyNoteToast({
    super.key,
    required this.message,
    this.joints,
    this.tint = StickyTint.lamp,
    this.hold = MotionSpecs.noteHold,
    this.onDismissed,
    this.actionLabel,
    this.onAction,
    this.stamp,
    this.onGone,
    this.paused = false,
    this.onScrolls,
  }) : assert((actionLabel == null) == (onAction == null));

  /// The text. It comes from `lib/strings.dart`, never a literal.
  final String message;

  /// Of the mug that [message] names (`Mug.nameJoints`), or null if it names
  /// none.
  final List<String>? joints;

  /// Paper tint of the slip.
  final StickyTint tint;

  /// How long the slip stays after it has risen.
  final Duration hold;

  /// True while the slip is put out of sight: its time stands still.
  final bool paused;

  /// Told when the words no longer fit and must be scrolled, or fit again.
  final ValueChanged<bool>? onScrolls;

  /// Called once, after the slip has sunk back.
  final VoidCallback? onDismissed;

  /// The text of the one button on the note (from `lib/strings.dart`), or null
  /// for a note with no button. Comes with [onAction].
  final String? actionLabel;

  /// Called when the button is tapped; the slip then sinks at once.
  final VoidCallback? onAction;

  /// The text of a red rubber stamp thumped onto the slip once it is up ("No.
  /// 50"), or null for none. Under reduced motion it is part of the slip's
  /// fade and does not thump.
  final String? stamp;

  /// Called when the slip has left the tree for good, however it left (its
  /// time, its button, a newer slip). It can be called more than once.
  final VoidCallback? onGone;

  /// True while a slip is on the nearest [Overlay] of [context], so a quiet
  /// slip can wait instead of replacing it.
  static bool isShowing(BuildContext context) {
    final StickyNoteToastHandle? handle = _shown[Overlay.of(context)];
    return handle != null && !handle.isGone;
  }

  /// Takes away at once the slip with a button that is showing on the nearest
  /// [Overlay] of [context], if there is one: a page whose own buttons it would
  /// lie over calls this as it opens. A slip with no button takes no touches
  /// and stays.
  static void dismissAction(BuildContext context) {
    final OverlayState overlay = Overlay.of(context);
    final StickyNoteToastHandle? handle = _shown[overlay];
    if (handle == null || !handle._hasAction) return;
    handle._remove();
    _tell(overlay, BookTabs.insetOf(context), handle._warnings);
  }

  /// Shows a slip on the nearest [Overlay], near the bottom of the screen, so
  /// it never covers the title sign or the scene at the top of a page. Shown
  /// from inside a book page with tabs, it stands [BookTabs.insetOf] higher,
  /// above the tabs. The height is read once: a slip shown on a pushed page
  /// that then pops back to Home stays where it was for the rest of its
  /// short hold. A slip that is still showing in the same overlay is
  /// replaced. The slip takes no touches, except that a slip with an
  /// [actionLabel] and an [onAction] has one button that does.
  ///
  /// A slip with a button has no time limit while a screen reader is on.
  ///
  /// A slip that [keep]s offers the Undo of a change, and nothing with no
  /// button takes its place: the [message] of such a slip is printed under the
  /// kept one instead, which then stays its full time again; a [stamp] comes
  /// down on the kept one. The handle that comes back for it is already gone.
  ///
  /// [about] says what an [isError] slip is about, so that [settle] can take it
  /// back.
  ///
  /// The slip stays [hold] after it has risen. Without [hold] an info slip
  /// stays `MotionSpecs.noteHold` (4 s), an [isError] slip
  /// `MotionSpecs.noteHoldError` (10 s) and a slip with a button
  /// `MotionSpecs.noteHoldUndo` (10 s).
  static StickyNoteToastHandle show(
    BuildContext context, {
    required String message,
    StickyTint tint = StickyTint.lamp,
    bool isError = false,
    SlipTopic? about,
    Duration? hold,
    String? actionLabel,
    VoidCallback? onAction,
    String? stamp,
    VoidCallback? onGone,
    List<String>? joints,
    bool keep = false,
  }) {
    final Duration holdFor =
        hold ??
        (stamp != null
            ? MotionSpecs.noteHoldStamp
            : onAction != null
            ? MotionSpecs.noteHoldUndo
            : isError
            ? MotionSpecs.noteHoldError
            : MotionSpecs.noteHold);
    final OverlayState overlay = Overlay.of(context);
    // On Home the slip stands above the tabs, never over them (art pass 3,
    // finding 10). Read once: the tabs do not move while it shows.
    final double nav = BookTabs.insetOf(context);
    return _pin(
      overlay,
      nav,
      message: message,
      joints: joints,
      tint: tint,
      isError: isError,
      about: about,
      hold: holdFor,
      actionLabel: actionLabel,
      onAction: onAction,
      stamp: stamp,
      onGone: onGone,
      keep: keep,
    );
  }

  /// Tells [warnings] that were printed under a slip that has left: under the
  /// one that is up now, or on a slip of their own with no button.
  static void _tell(OverlayState overlay, double nav, List<_Warning> warnings) {
    if (warnings.isEmpty || !overlay.mounted) return;
    final StickyNoteToastHandle? up = _shown[overlay];
    if (up != null) {
      for (final _Warning w in warnings) {
        up._print(w.text, isError: true, about: w.about);
      }
      return;
    }
    _pin(
      overlay,
      nav,
      message: '',
      tint: StickyTint.heart,
      isError: true,
      hold: MotionSpecs.noteHoldError,
      warnings: warnings,
    );
  }

  /// The newest warning, and "Not saved": more would not fit a small phone.
  static Set<String> _shownWarnings(List<_Warning> warnings) {
    final _Warning? newest = warnings
        .where((_Warning w) => w.about != SlipTopic.save)
        .lastOrNull;
    return {
      for (final _Warning w in warnings)
        if (w == newest || w.about == SlipTopic.save) w.text,
    };
  }

  static StickyNoteToastHandle _pin(
    OverlayState overlay,
    double nav, {
    required String message,
    required StickyTint tint,
    required bool isError,
    required Duration hold,
    SlipTopic? about,
    List<String>? joints,
    String? actionLabel,
    VoidCallback? onAction,
    String? stamp,
    VoidCallback? onGone,
    bool keep = false,
    List<_Warning> warnings = const [],
  }) {
    final StickyNoteToastHandle? old = _shown[overlay];
    if (onAction == null && old != null && old._isKeeping) {
      old._print(message, isError: isError, about: about, stamp: stamp);
      return StickyNoteToastHandle._(
        overlay,
        old._entry,
        old._key,
        null,
        false,
        false,
      ).._removed = true;
    }
    // A warning printed on a kept slip stays on the one that joins it. One told
    // on a slip of its own goes on to the next slip, and no further.
    final List<_Warning> carried = [
      ...warnings,
      if (old != null && (old._bare || (keep && old._keeps)))
        ...old._warnings,
    ];
    // Long enough to read what is carried.
    final Duration holdFor =
        carried.isNotEmpty && hold < MotionSpecs.noteHoldError
        ? MotionSpecs.noteHoldError
        : hold;
    old?._remove();
    final GlobalKey<StickyNoteToastState> key =
        GlobalKey<StickyNoteToastState>();
    late final StickyNoteToastHandle handle;
    final OverlayEntry entry = OverlayEntry(
      builder: (BuildContext context) {
        final EdgeInsets inset = MediaQuery.paddingOf(context);
        final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
        // The tabs' room already holds the bottom safe area.
        final double base = nav > 0 ? nav : inset.bottom;
        final double bottom =
            (keyboard > base ? keyboard : base) + AppSpacing.l;
        // Never more than half the screen: the page stays in sight and can be
        // used, whatever the slip has to say.
        final double height = MediaQuery.sizeOf(context).height;
        final double room = math.min(
          height / 2,
          height - bottom - inset.top - AppSpacing.s,
        );
        return Positioned(
          bottom: bottom,
          left: 0,
          right: 0,
          child: Offstage(
            offstage: handle._hidden > 0,
            // A slip with no button takes no touches, unless its words must
            // be scrolled.
            child: IgnorePointer(
              ignoring: onAction == null && !handle._scrolls,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: math.max(0, room)),
                  child: StickyNoteToast(
                    onScrolls: (bool scrolls) => handle._setScrolls(scrolls),
                    key: key,
                    message: <String>[
                      if (message.isNotEmpty) message,
                      ?handle._under,
                      ..._shownWarnings(handle._warnings),
                    ].join('\n'),
                    joints: joints,
                    tint: tint,
                    hold: holdFor,
                    onDismissed: () => handle._remove(),
                    actionLabel: actionLabel,
                    onAction: onAction == null
                        ? null
                        : () {
                            onAction();
                            // The button takes the slip away, not what it still
                            // had to say.
                            if (handle._warnings.isEmpty) return;
                            handle._remove();
                            _tell(overlay, nav, handle._warnings);
                          },
                    stamp: handle._stamped ?? stamp,
                    onGone: onGone,
                    paused: handle._hidden > 0,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    handle = StickyNoteToastHandle._(
      overlay,
      entry,
      key,
      onGone,
      onAction != null,
      keep,
    );
    handle._warnings.addAll(carried);
    handle._bare = message.isEmpty;
    if (isError) handle._about = about;
    _shown[overlay] = handle;
    overlay.insert(entry);
    return handle;
  }

  /// True while a slip that keeps an Undo is on the nearest [Overlay] of
  /// [context]: a slip that only confirms something is then left out.
  static bool isKeeping(BuildContext context) =>
      _shown[Overlay.of(context)]?._isKeeping ?? false;

  /// What [topic] is about works now: no error about it holds any more. They go
  /// from the slip that is up, and a slip that says nothing else goes too.
  static void settle(BuildContext context, SlipTopic topic) {
    final OverlayState overlay = Overlay.of(context);
    final StickyNoteToastHandle? handle = _shown[overlay];
    if (handle == null) return;
    handle._warnings.removeWhere((_Warning w) => w.about == topic);
    final bool over = handle._about == topic;
    if (over && handle._warnings.isEmpty) {
      handle.dismiss();
    } else if (over || (handle._bare && handle._warnings.isEmpty)) {
      handle._remove();
      _tell(overlay, BookTabs.insetOf(context), handle._warnings);
    } else {
      handle._entry.markNeedsBuild();
    }
  }

  /// Puts a slip with a button out of sight while [question] is open, so it
  /// does not lie over the answers on a small screen. It comes back with its
  /// full time, and what it offers stays on offer.
  static Future<T> hiddenWhile<T>(
    BuildContext context,
    Future<T> Function() question,
  ) async {
    final OverlayState? overlay = Navigator.maybeOf(
      context,
      rootNavigator: true,
    )?.overlay;
    final StickyNoteToastHandle? handle = overlay == null
        ? null
        : _shown[overlay];
    if (handle == null || !handle._hasAction) return question();
    handle._hide(1);
    try {
      return await question();
    } finally {
      handle._hide(-1);
    }
  }

  static final Expando<StickyNoteToastHandle> _shown =
      Expando<StickyNoteToastHandle>('StickyNoteToast');

  @override
  State<StickyNoteToast> createState() => StickyNoteToastState();
}

/// Lets the caller peel a shown note off early, or find out it is gone.
class StickyNoteToastHandle {
  StickyNoteToastHandle._(
    this._overlay,
    this._entry,
    this._key,
    this._onGone,
    this._hasAction,
    this._keeps,
  );

  final VoidCallback? _onGone;
  final bool _hasAction;
  final bool _keeps;

  /// The words of a later slip, printed under a kept one, and the warnings: a
  /// later error does not hide an earlier one.
  String? _under;
  final List<_Warning> _warnings = [];
  String? _stamped;

  /// What the slip's own message is about, when that is an error.
  SlipTopic? _about;

  /// True for a slip that says nothing but its warnings. The next one takes
  /// them over.
  bool _bare = false;

  /// How many open questions have put the slip out of sight.
  int _hidden = 0;

  /// True when the words do not fit the screen.
  bool _scrolls = false;

  void _setScrolls(bool scrolls) {
    _scrolls = scrolls;
    if (!_removed) _entry.markNeedsBuild();
  }

  void _hide(int by) {
    _hidden += by;
    if (!_removed) _entry.markNeedsBuild();
  }

  /// A kept Undo that is still on offer: not gone, not on its way down.
  bool get _isKeeping =>
      _keeps && !_removed && !(_key.currentState?._leaving ?? false);

  void _print(
    String message, {
    required bool isError,
    SlipTopic? about,
    String? stamp,
  }) {
    if (isError) {
      // Said again, it is the newest again.
      final _Warning warning = (text: message, about: about);
      _warnings
        ..remove(warning)
        ..add(warning);
    } else {
      _under = message;
    }
    _stamped = stamp ?? _stamped;
    _entry.markNeedsBuild();
  }

  final OverlayState _overlay;
  final OverlayEntry _entry;
  final GlobalKey<StickyNoteToastState> _key;
  bool _removed = false;

  /// True once the note has left the overlay.
  bool get isGone => _removed;

  /// Sinks the slip now.
  void dismiss() {
    if (_removed) return;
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
    // Also here: a slip replaced before its first frame has no state.
    _onGone?.call();
  }
}

/// State of [StickyNoteToast]. Public so a handle can call [dismiss].
class StickyNoteToastState extends State<StickyNoteToast>
    with TickerProviderStateMixin {
  /// 0 to 1 is the rise, 1 to 2 is the sink.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    upperBound: 2,
  );
  Timer? _holdTimer;
  late final AnimationController _stamp = AnimationController(
    vsync: this,
    duration: MotionSpecs.stampThump,
  );
  Animation<double>? _stampIn;
  AppMotion _motion = AppMotion.standard;
  MotionPose _pose = _reducedPose;
  bool _started = false;
  bool _leaving = false;

  /// True once the slip has risen.
  bool _up = false;

  /// True while a screen reader is on and the slip has a button: no clock.
  bool _untimed = false;

  /// True when the words do not fit and can be scrolled.
  bool _scrolls = false;

  bool _onMetrics(ScrollMetricsNotification n) {
    final bool scrolls = n.metrics.maxScrollExtent > 0;
    if (scrolls != _scrolls) {
      setState(() => _scrolls = scrolls);
      widget.onScrolls?.call(scrolls);
    }
    return true;
  }

  @override
  void didUpdateWidget(StickyNoteToast oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A stamp for a slip that is up already; a rising one gets it in _afterIn.
    if (oldWidget.stamp == null &&
        widget.stamp != null &&
        _up &&
        !_motion.reduced) {
      _stamp.forward(from: 0);
    }
    if (oldWidget.paused != widget.paused) {
      _holdTimer?.cancel();
      _holdTimer = widget.paused || _untimed || _leaving
          ? null
          : Timer(widget.hold, dismiss);
    }
    // More words on the slip: its time starts again.
    if (oldWidget.message != widget.message &&
        _holdTimer != null &&
        !_leaving) {
      _holdTimer!.cancel();
      _holdTimer = Timer(widget.hold, dismiss);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final untimed =
        widget.onAction != null &&
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
    if (_started && untimed != _untimed && !_leaving) {
      // The screen reader was switched while the slip was up.
      _holdTimer?.cancel();
      _holdTimer = untimed || widget.paused
          ? null
          : Timer(
              (_up ? Duration.zero : _motion.noteIn) + widget.hold,
              dismiss,
            );
    }
    _untimed = untimed;
    _motion = AppMotion.of(context);
    _pose = _motion.reduced
        ? _reducedPose
        : SlipPose(inCurve: _motion.noteCurve);
    if (_started) return;
    _started = true;
    _stampIn = _stamp;
    // A note with a button counts its time from now, not from the end of the
    // rise: the rise needs frames, so a note that is left in the background
    // mid-rise would otherwise still be there long after.
    if (widget.onAction != null && !_untimed && !widget.paused) {
      _holdTimer = Timer(_motion.noteIn + widget.hold, dismiss);
    }
    _controller
        .animateTo(1, duration: _motion.noteIn, curve: Curves.linear)
        .whenComplete(_afterIn);
  }

  void _afterIn() {
    if (!mounted || _leaving) return;
    _up = true;
    // The stamp comes down once the slip is up.
    if (widget.stamp != null && !_motion.reduced) _stamp.forward();
    if (!_untimed && !widget.paused) {
      _holdTimer ??= Timer(widget.hold, dismiss);
    }
  }

  void _action() {
    if (_leaving) return;
    widget.onAction?.call();
    dismiss();
  }

  /// Sinks the slip now. Does nothing if it is already leaving.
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
    _stamp.dispose();
    widget.onGone?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A live region, so a screen reader reads the note out when it appears,
    // as it did for the snack bar this replaces.
    return Semantics(
      liveRegion: true,
      container: true,
      label: widget.message,
      // A slip with no clock can still be put away by a screen reader.
      onDismiss: _untimed ? dismiss : null,
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetrics,
        child: MotionPoseBox(
          animation: _controller,
          pose: _pose,
          child: _Note(
            message: widget.message,
            joints: widget.joints,
            tint: widget.tint.pencil,
            ink: context.pencil.colors.noteInk,
            style: Theme.of(context).textTheme.labelLarge,
            actionLabel: widget.actionLabel,
            onAction: widget.onAction == null ? null : _action,
            stamp: widget.stamp,
            stampIn: _motion.reduced ? null : _stampIn,
            scrolls: _scrolls,
          ),
        ),
      ),
    );
  }
}

/// The paper of the slip: flat note paper with a pencil outline, the message
/// printed straight on it and, when there is one, the one button as a small
/// tab under the message.
class _Note extends StatelessWidget {
  const _Note({
    required this.message,
    this.joints,
    required this.tint,
    required this.ink,
    required this.style,
    this.actionLabel,
    this.onAction,
    this.stamp,
    this.stampIn,
    required this.scrolls,
  });

  /// True when the words do not fit: they take touches then, to be scrolled.
  final bool scrolls;

  /// The width of a short slip with no button.
  static const double _width = 176;

  /// The most a wide slip takes, so it stays a slip on a tablet.
  static const double _maxWidth = 420;

  /// A message of more lines than this at [_width] gets the wide slip.
  static const int _shortLines = 3;

  /// True when the message would make a tall, thin slip.
  bool _isLong(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: message,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: _width - 2 * AppSpacing.m);
    final lines = painter.computeLineMetrics().length;
    painter.dispose();
    return lines > _shortLines;
  }

  final String message;
  final List<String>? joints;
  final PencilTint tint;
  final Color ink;
  final TextStyle? style;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? stamp;

  /// 0 to 1 as the stamp comes down; null for the stamp at rest.
  final Animation<double>? stampIn;

  @override
  Widget build(BuildContext context) {
    final String? label = actionLabel;
    final VoidCallback? action = onAction;
    final AppColors colors = context.pencil.colors;
    // The message is read out by the live region around the slip.
    final Widget text = ExcludeSemantics(
      child: joints == null
          ? Text(
              message,
              textAlign: TextAlign.center,
              style: style?.copyWith(color: ink),
            )
          : WholeName(
              message,
              joints: joints!,
              align: TextAlign.center,
              style: style?.copyWith(color: ink),
            ),
    );
    final String? stampText = stamp;
    final Widget body = stampText == null
        ? text
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              text,
              const SizedBox(height: AppSpacing.xs),
              RubberStamp(text: stampText, thump: stampIn),
            ],
          );
    // A slip with a button or a long text takes the page width: a thin one
    // grows tall, covers the page and cuts its own button.
    final double room = MediaQuery.sizeOf(context).width - 2 * AppSpacing.m;
    return SizedBox(
      width: label != null || _isLong(context)
          ? room.clamp(_width, _maxWidth)
          : _width,
      child: CustomPaint(
        painter: SlipPainter(fill: colors.noteFill(tint), line: colors.pencil),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.m,
            AppSpacing.s,
            AppSpacing.m,
            // The button is a tap-sized piece with its own air.
            label == null ? AppSpacing.s : AppSpacing.xs,
          ),
          child: label == null || action == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[Flexible(child: _Scroll(child: body))],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Only the button takes touches, not the paper, unless
                    // the words must be scrolled.
                    Flexible(
                      child: IgnorePointer(
                        ignoring: !scrolls,
                        child: _Scroll(child: body),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Align(
                      child: _UndoTab(label: label, onPressed: action),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The slip's words, scrolled when they do not fit. No stretch or glow at the
/// ends: nothing moves the paper's print.
class _Scroll extends StatelessWidget {
  const _Scroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context)
        .copyWith(overscroll: false, scrollbars: false),
    child: SingleChildScrollView(
      primary: false,
      physics: const ClampingScrollPhysics(),
      child: child,
    ),
  );
}

/// The slip's one button. White, as every Undo is: red is for the main action.
class _UndoTab extends StatelessWidget {
  const _UndoTab({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => PencilButton(
    label: label,
    primary: false,
    // Narrow sides keep it on one line, and the slip low.
    tight: true,
    maxLines: 3,
    onPressed: onPressed,
  );
}

/// A flat slip of paper: the fill and a pencil outline. No shadow, no tape.
class SlipPainter extends CustomPainter {
  SlipPainter({required this.fill, required this.line});

  final Color fill;
  final Color line;

  /// Corner radius of the slip, in dp.
  static const double radius = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect box = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(PencilTokens.lineWidth / 2),
      const Radius.circular(radius),
    );
    canvas.drawRRect(box, Paint()..color = fill);
    canvas.drawRRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = PencilTokens.lineWidth
        ..color = line,
    );
  }

  @override
  bool shouldRepaint(SlipPainter old) => old.fill != fill || old.line != line;
}

/// A red rubber stamp: a text in a double frame, in the theme's red ink,
/// tilted a few degrees. With [thump] it comes down onto the slip over
/// `MotionSpecs.stampThump` (scale 1.4 to 1, from a tilt of
/// `MotionSpecs.stampTiltFrom` degrees, fading in over the first part);
/// without it the stamp is at rest. Transform and opacity only.
class RubberStamp extends StatelessWidget {
  const RubberStamp({super.key, required this.text, this.thump});

  final String text;

  /// 0 (not yet stamped) to 1 (stamped), or null for a stamp at rest.
  final Animation<double>? thump;

  /// Where the tilt comes to rest, in degrees.
  static const double restDegrees = -6;

  @override
  Widget build(BuildContext context) {
    final Color ink = context.pencil.colors.danger;
    final Widget face = DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: ink, width: 2.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: ink, width: 1),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s,
              vertical: AppSpacing.xs,
            ),
            child: Text(
              text,
              maxLines: 1,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(color: ink, letterSpacing: 1),
            ),
          ),
        ),
      ),
    );
    final Animation<double>? t = thump;
    if (t == null) {
      return ExcludeSemantics(
        child: Transform.rotate(
          angle: restDegrees * math.pi / 180,
          child: face,
        ),
      );
    }
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: t,
        child: face,
        builder: (BuildContext context, Widget? child) {
          final double p = Curves.easeIn.transform(t.value);
          final double degrees =
              MotionSpecs.stampTiltFrom +
              (restDegrees - MotionSpecs.stampTiltFrom) * p;
          // Nothing before the stamp comes down; fully inked by the landing.
          final double ink = (t.value / 0.4).clamp(0.0, 1.0);
          return Opacity(
            opacity: t.value == 0 ? 0 : ink,
            child: Transform.rotate(
              angle: degrees * math.pi / 180,
              child: Transform.scale(
                scale: 1 + (MotionSpecs.stampScale - 1) * (1 - p),
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}
