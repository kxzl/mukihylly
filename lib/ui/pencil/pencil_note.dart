// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';
import '../ui_scale.dart';
import 'pencil_geometry.dart';
import 'pencil_painters.dart';
import 'pencil_widgets.dart';
import '../motion/sticky_note_toast.dart';

typedef _T = PencilTokens;

/// A sticky note (style guide: confirmations are sticky notes): a
/// near-square scissor cut in a note [tint] (the light pastel by day, the
/// dimmed night version at night), the pencil outline, a strip of [tape] and
/// a flat sliver. Text on it reads in the theme ink (`noteInk`) at
/// full contrast in both themes. With [index] the paper tilts 0.3 to 0.6
/// degrees (the guide's range for a card with text); the [child] (text,
/// buttons) stands straight.
///
/// The paper of [showPencilConfirm], [PencilNoteDialog] and the sticky-note
/// toast.
class PencilNote extends StatelessWidget {
  const PencilNote({
    super.key,
    required this.child,
    this.tint = PencilTint.lamp,
    this.tape = true,
    this.index,
    this.padding = const EdgeInsets.all(AppSpacing.m),
  });

  final Widget child;
  final PencilTint tint;
  final bool tape;

  /// Seeds the cut and the tilt; null for no tilt.
  final int? index;

  /// Room between the paper's edge and [child].
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final i = index;
    final top = NotePainter.paperTop(tape);
    final paper = CustomPaint(
      painter: NotePainter(
        style,
        paper: style.clear ? style.colors.card : style.colors.noteFill(tint),
        seed: 15 + (i == null ? 0 : pencilHash(i) % 4),
        tape: tape,
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: i == null
              ? paper
              : Transform.rotate(
                  angle: pencilTilt(i, _T.noteTiltMin, _T.noteTiltMax),
                  child: paper,
                ),
        ),
        Padding(
          // The paper starts below the tape and stops above the sliver.
          padding: padding.add(EdgeInsets.only(top: top, bottom: 5)),
          child: DefaultTextStyle.merge(
            // Through the kit label style, so the contrast test can hide it.
            style: PencilStyle.label(
              DefaultTextStyle.of(context).style,
              DefaultTextStyle.of(context).style.fontSize ?? AppTextSizes.body,
              style.colors.noteInk,
              weight:
                  DefaultTextStyle.of(context).style.fontWeight ??
                  AppFontWeights.body,
            ),
            child: child,
          ),
        ),
      ],
    );
  }
}

/// A dialog laid out on a [PencilNote]: [title] in the section-title hand,
/// then [content], then [actions] (kit buttons, those of a question from
/// [pencilAnswers]; they stack when they do not fit side by side). It scrolls when large text
/// makes it taller than the screen. Show it with [showPencilDialog]; a plain
/// yes or no is [showPencilConfirm].
class PencilNoteDialog extends StatelessWidget {
  const PencilNoteDialog({
    super.key,
    required this.title,
    this.heading,
    this.content,
    this.actions = const [],
    this.tint = PencilTint.lamp,
  });

  final String title;

  /// Drawn in place of [title], which a screen reader still says for the
  /// dialog; null for the title itself.
  final Widget? heading;
  final Widget? content;
  final List<Widget> actions;
  final PencilTint tint;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final body = content;
    // Large text needs the width more than the note needs its margins.
    final roomy = UiScale.isRoomy(context);
    final side = roomy ? AppSpacing.m : AppSpacing.l;
    return Material(
      // Text styles and ink for the content, and no paint of its own.
      type: MaterialType.transparency,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: title,
        // Above the keyboard when a field in [content] has focus.
        child: AnimatedPadding(
          padding: MediaQuery.viewInsetsOf(context),
          duration: context.appMotion.fade,
          curve: Curves.easeOut,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: roomy ? AppSpacing.s : _T.dialogMargin,
                  vertical: _T.dialogMargin,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: _T.dialogMaxWidth,
                  ),
                  child: _Flap(
                    child: PencilNote(
                      tint: tint,
                      index: 0,
                      padding: EdgeInsets.fromLTRB(
                        side,
                        AppSpacing.m,
                        side,
                        AppSpacing.m,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading ??
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  style: style.sectionTitle,
                                  // The plain letters are wider: a long word
                                  // must still fit the note.
                                  textScaler: style.clear
                                      ? MediaQuery.textScalerOf(context)
                                            .clamp(maxScaleFactor: 1.4)
                                      : null,
                                ),
                              ),
                          if (body != null) ...[
                            const SizedBox(height: AppSpacing.s),
                            DefaultTextStyle.merge(
                              style: pencilLabelStyle(
                                context,
                                AppTextSizes.body,
                                style.colors.noteInk,
                                weight: AppFontWeights.body,
                              ).copyWith(height: 1.35),
                              child: body,
                            ),
                          ],
                          if (actions.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.m),
                            OverflowBar(
                              alignment: MainAxisAlignment.end,
                              overflowAlignment: OverflowBarAlignment.end,
                              spacing: AppSpacing.s,
                              overflowSpacing: AppSpacing.s,
                              children: actions,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows [builder] (usually a [PencilNoteDialog]) as a modal flap over a
/// flat scrim: the scrim fades in with the route, and the [PencilNoteDialog]
/// unfolds from the crease at its top ([_Flap]); a plain fade under reduced
/// motion. No blur, no shadow. Pop it with `Navigator.pop(context, value)`.
Future<T?> showPencilDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final style = context.pencil;
  final motion = context.appMotion;
  final navigator = Navigator.of(context, rootNavigator: true);
  final labels = MaterialLocalizations.of(context);
  // An Undo slip must not lie over the answers.
  return StickyNoteToast.hiddenWhile(
    context,
    () => navigator.push<T>(
      _NoteRoute<T>(
        barrierDismissible: barrierDismissible,
        barrierLabel: labels.modalBarrierDismissLabel,
        barrierColor: style.colors.inkFixed.withValues(
          alpha: style.clear
              ? .65
              : style.isDark
              ? _T.dialogScrimNight
              : _T.dialogScrim,
        ),
        transitionDuration: motion.reduced ? motion.fade : motion.noteIn,
        pageBuilder: (context, _, _) => builder(context),
        // The flap plays inside the dialog, hinged on the note's own top edge.
        transitionBuilder: (context, animation, _, child) => child,
      ),
    ),
  );
}

/// The route of a note. A closing route lets taps through to the page under
/// it, so the second tap of a double tap on an answer would press what lies
/// there. This one holds them until the note is gone.
class _NoteRoute<T> extends RawDialogRoute<T> {
  _NoteRoute({
    required super.pageBuilder,
    super.barrierDismissible,
    super.barrierLabel,
    super.barrierColor,
    super.transitionDuration,
    super.transitionBuilder,
  });

  @override
  Iterable<OverlayEntry> createOverlayEntries() => [
    OverlayEntry(builder: (_) => const AbsorbPointer(child: SizedBox.expand())),
    ...super.createOverlayEntries(),
  ];
}

/// The paper of a dialog as a flap (plan, "Dialogs"): it hangs from a crease
/// at its top and unfolds from lying back (`PagesBookTokens.flapDegrees`) to
/// flat as the dialog route runs, and folds back on the way out. It plays
/// from one snapshot, so the text is not drawn again per frame; at rest the
/// note is live. Under reduced motion it fades. Without a route animation
/// (a note laid in a page) it is the note as it is.
class _Flap extends StatelessWidget {
  const _Flap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null) return child;
    final motion = context.appMotion;
    return MotionPoseBox(
      animation: animation,
      pose: motion.reduced ? const FadePose() : FlapPose(motion.noteCurve),
      child: _NoteSnapshot(animation: animation, child: child),
    );
  }
}

/// The flap's pose: hidden at 0, then hinged on the top edge and unfolding
/// from `PagesBookTokens.flapDegrees` to flat, with the note's overshoot.
class FlapPose extends MotionPose {
  const FlapPose(this.curve);

  /// Easing of the unfolding, `AppMotion.noteCurve`.
  final Curve curve;

  static const double _toRadians = 3.141592653589793 / 180;

  @override
  double opacityAt(double t) => t <= 0 ? 0 : 1;

  @override
  bool writeTransform(Matrix4 out, double t, Size size) {
    if (t >= 1) return false;
    final cx = size.width / 2;
    out.translateByDouble(cx, 0, 0, 1);
    applyPerspective(out, PagesBookTokens.flapPerspective);
    out
      ..rotateX(
        PagesBookTokens.flapDegrees * _toRadians * (1 - curve.transform(t)),
      )
      ..translateByDouble(-cx, 0, 0, 1);
    return true;
  }
}

/// While the note moves it is drawn from one picture (text-bearing motion
/// plays from a snapshot, as the mug flight and the page turn do). At rest it
/// is live, so a field or a button press inside works as usual.
class _NoteSnapshot extends StatefulWidget {
  const _NoteSnapshot({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_NoteSnapshot> createState() => _NoteSnapshotState();
}

class _NoteSnapshotState extends State<_NoteSnapshot> {
  final SnapshotController _snapshot = SnapshotController();

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_onStatus);
    _onStatus(widget.animation.status);
  }

  @override
  void didUpdateWidget(_NoteSnapshot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.animation, widget.animation)) {
      oldWidget.animation.removeStatusListener(_onStatus);
      widget.animation.addStatusListener(_onStatus);
      _onStatus(widget.animation.status);
    }
  }

  void _onStatus(AnimationStatus status) =>
      _snapshot.allowSnapshotting = status.isAnimating;

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _snapshot,
    mode: SnapshotMode.permissive,
    child: widget.child,
  );
}

/// Asks [title] (and [message]) on a sticky note with two kit buttons:
/// [cancelLabel], which changes nothing, and then [confirmLabel]. True only
/// when the confirm button was pressed; a tap outside or Back is false. Labels
/// come from `lib/strings.dart`.
///
/// [loses] says whether the yes deletes, removes or replaces something, may
/// cost money, or cannot be undone. Then the red button is the way out, and the yes is white;
/// else red is on the yes, the main action. Every question must say which.
Future<bool> showPencilConfirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  required String cancelLabel,
  required bool loses,
  Widget? heading,
  PencilTint tint = PencilTint.lamp,
}) async {
  final ok = await showPencilDialog<bool>(
    context,
    builder: (context) => PencilNoteDialog(
      title: title,
      heading: heading,
      tint: tint,
      content: message == null ? null : Text(message),
      actions: pencilAnswers(
        no: cancelLabel,
        onNo: () => Navigator.of(context).pop(false),
        yes: confirmLabel,
        onYes: () => Navigator.of(context).pop(true),
        loses: loses,
      ),
    ),
  );
  return ok ?? false;
}

/// The two answers of every question, in one order: first [no], the one that
/// changes nothing, then [yes]. Red is on [no] when the yes [loses] something,
/// else on [yes]. For a question that needs more than [showPencilConfirm].
List<Widget> pencilAnswers({
  required String no,
  required VoidCallback? onNo,
  required String yes,
  required VoidCallback? onYes,
  required bool loses,
}) => [
  PencilButton(label: no, primary: loses, index: 1, onPressed: onNo),
  PencilButton(label: yes, primary: !loses, onPressed: onYes),
];
