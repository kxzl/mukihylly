// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import 'setting_text.dart';

/// A row of a settings group (printed on the page under the group's band, so
/// its text reads in the page ink) with a title, a line of state and
/// optional [actions] under it. With an [onTap] the row opens a page or a
/// question: it is one button with an arrow at its end, and lifts when pressed
/// (a [PencilPressable]).
class NoteRow extends StatelessWidget {
  const NoteRow({
    super.key,
    required this.title,
    this.state,
    this.onTap,
    this.error,
    this.leading,
    this.actions = const [],
  });

  final String title;

  /// What the row says now, or null when the title or a button says it all.
  final String? state;
  final VoidCallback? onTap;

  /// An error line under [state], or null.
  final String? error;

  /// A small drawing before the title, or null.
  final Widget? leading;

  /// Buttons under the state line, for example Download and Cancel.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final tap = onTap;
    final content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: tap == null ? 0 : AppSizes.tap),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: settingTitle(context)),
                if (state case final line?)
                  Text(line, style: settingState(context)),
              ],
            ),
          ),
          if (tap != null) ...[
            const SizedBox(width: AppSpacing.s),
            PencilIcon(
              PencilGlyph.forward,
              size: AppIconSizes.small,
              ink: c.ink,
            ),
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
            semanticLabel: state == null ? title : settingLabel(title, state!),
            builder: (context, press, lift, focused) => DecoratedBox(
              // The focus mark of a keyboard user: a pencil line under the row.
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: focused ? c.ink : c.ink.withValues(alpha: 0),
                    width: 1.5,
                  ),
                ),
              ),
              // The label above says it all: the texts are not read again.
              child: ExcludeSemantics(
                child: PencilLiftChild(
                  press: press,
                  lift: lift,
                  child: content,
                ),
              ),
            ),
          ),
        if (error != null) ...[
          const SizedBox(height: AppSpacing.xs),
          // Red is for things you tap: an error reads in bold ink.
          Text(error!, style: settingError(context)),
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
