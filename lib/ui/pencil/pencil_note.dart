// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'pencil_geometry.dart';
import 'pencil_painters.dart';
import 'pencil_widgets.dart';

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
        paper: style.colors.noteFill(tint),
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
/// then [content], then [actions] (kit buttons, the confirming one last; they
/// stack when they do not fit side by side). It scrolls when large text
/// makes it taller than the screen. Show it with [showPencilDialog]; a plain
/// yes or no is [showPencilConfirm].
class PencilNoteDialog extends StatelessWidget {
  const PencilNoteDialog({
    super.key,
    required this.title,
    this.content,
    this.actions = const [],
    this.tint = PencilTint.lamp,
  });

  final String title;
  final Widget? content;
  final List<Widget> actions;
  final PencilTint tint;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    final body = content;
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
                padding: const EdgeInsets.all(_T.dialogMargin),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: _T.dialogMaxWidth,
                  ),
                  child: PencilNote(
                    tint: tint,
                    index: 0,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.l,
                      AppSpacing.m,
                      AppSpacing.l,
                      AppSpacing.m,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(title, style: style.sectionTitle),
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
    );
  }
}

/// Shows [builder] (usually a [PencilNoteDialog]) as a modal note over a
/// flat scrim: it drops in with a short fade (a plain fade under reduced
/// motion). No blur, no shadow. Pop it with `Navigator.pop(context, value)`.
Future<T?> showPencilDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final style = context.pencil;
  final motion = context.appMotion;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: style.colors.inkFixed.withValues(
      alpha: style.isDark ? _T.dialogScrimNight : _T.dialogScrim,
    ),
    transitionDuration: motion.reduced ? motion.fade : motion.noteIn,
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (context, animation, _, child) {
      final faded = FadeTransition(
        opacity: animation,
        child: _NoteSnapshot(animation: animation, child: child),
      );
      if (motion.reduced) return faded;
      return SlideTransition(
        position: Tween(
          begin: const Offset(0, -0.03),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: motion.noteCurve)),
        child: faded,
      );
    },
  );
}

/// While the note fades and slides it is drawn from one picture (text-bearing
/// motion plays from a snapshot, as the mug flight and the page turn do). At
/// rest it is live, so a field or a button press inside works as usual.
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
/// [cancelLabel] (secondary) and [confirmLabel] (primary). True only when
/// the confirm button was pressed; a tap outside or Back is false. Labels
/// come from `lib/strings.dart`.
Future<bool> showPencilConfirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  required String cancelLabel,
  PencilTint tint = PencilTint.lamp,
}) async {
  final ok = await showPencilDialog<bool>(
    context,
    builder: (context) => PencilNoteDialog(
      title: title,
      tint: tint,
      content: message == null ? null : Text(message),
      actions: [
        PencilButton(
          label: cancelLabel,
          primary: false,
          index: 1,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        PencilButton(
          label: confirmLabel,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return ok ?? false;
}
