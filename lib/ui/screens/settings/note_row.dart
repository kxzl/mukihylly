// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// A row of a settings note with a title, a line of state and optional
/// [actions] under it. Tapping the row calls [onTap].
class NoteRow extends StatelessWidget {
  const NoteRow({
    super.key,
    required this.title,
    required this.state,
    this.onTap,
    this.error,
    this.actions = const [],
  });

  final String title;

  /// What the row says now.
  final String state;
  final VoidCallback? onTap;

  /// An error line under [state], or null.
  final String? error;

  /// Buttons under the state line, for example Download and Cancel.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          textColor: colors.noteInk,
          title: Text(title),
          subtitle: Text(state),
          subtitleTextStyle: text.bodyMedium?.copyWith(
            color: colors.noteInkSoft,
          ),
          onTap: onTap,
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
            child: Text(
              error!,
              style: text.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
            child: Wrap(spacing: AppSpacing.s, children: actions),
          ),
      ],
    );
  }
}
