// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import 'setting_text.dart';

/// A row of a settings group (it sits on a tinted note, so its text reads in
/// the note ink) with a title, a line of state and optional
/// [actions] under it. With an [onTap] the row is one button that lifts when
/// pressed (a [PencilPressable], as the group card itself is not tappable);
/// [arrow] adds the forward mark of a row that opens a screen.
class NoteRow extends StatelessWidget {
  const NoteRow({
    super.key,
    required this.title,
    required this.state,
    this.onTap,
    this.error,
    this.arrow = false,
    this.actions = const [],
  });

  final String title;

  /// What the row says now.
  final String state;
  final VoidCallback? onTap;

  /// An error line under [state], or null.
  final String? error;

  /// Whether to show the forward mark.
  final bool arrow;

  /// Buttons under the state line, for example Download and Cancel.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final tap = onTap;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.tap),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: settingTitle(context, onNote: true)),
                Text(state, style: settingState(context, onNote: true)),
              ],
            ),
          ),
          if (arrow) ...[
            const SizedBox(width: AppSpacing.s),
            PencilIcon(PencilGlyph.forward, ink: c.noteInk),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (tap == null)
          content
        else
          PencilPressable(
            onTap: tap,
            semanticLabel: settingLabel(title, state),
            builder: (context, press, lift, focused) => DecoratedBox(
              // The focus mark of a keyboard user: a pencil line under the row.
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: focused ? c.noteInk : c.noteInk.withValues(alpha: 0),
                    width: 1.5,
                  ),
                ),
              ),
              child: PencilLiftChild(press: press, lift: lift, child: content),
            ),
          ),
        if (error != null) ...[
          const SizedBox(height: AppSpacing.xs),
          // Red is for things you tap: an error reads in bold ink.
          Text(error!, style: settingError(context, onNote: true)),
        ],
        if (actions.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.s),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: actions,
          ),
        ],
      ],
    );
  }
}
