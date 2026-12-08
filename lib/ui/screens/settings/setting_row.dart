// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import 'setting_segments.dart';

/// A row of a settings note that holds its choices inline: the title, a line
/// that says what the current choice means, an optional [note], and the
/// joined segmented control.
class SettingRow<T> extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.state,
    required this.options,
    required this.value,
    required this.onChanged,
    this.title,
    this.note,
  });

  /// The row title, or null when the heading of the note already names the
  /// row (the Language note).
  final String? title;

  /// What the current choice means, like "Follows my phone".
  final String state;

  /// A small extra line under [state], or null.
  final String? note;
  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final soft = text.bodyMedium?.copyWith(color: colors.noteInkSoft);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Text(
              title!,
              style: text.titleMedium?.copyWith(color: colors.noteInk),
            ),
          Text(state, style: soft),
          if (note != null) Text(note!, style: soft),
          const SizedBox(height: AppSpacing.s),
          SettingSegments<T>(
            options: options,
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
