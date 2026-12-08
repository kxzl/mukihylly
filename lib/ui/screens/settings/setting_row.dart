// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import 'setting_pills.dart';

/// A row of a settings note that holds its choices inline: the title, a line
/// that says what the current choice means, an optional [note], and the pills.
class SettingRow<T> extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    required this.state,
    required this.options,
    required this.value,
    required this.onChanged,
    this.note,
  });

  final String title;

  /// What the current choice means, like "Follows my phone".
  final String state;

  /// A small extra line under [state], or null.
  final String? note;
  final List<PillOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final soft = text.bodyMedium?.copyWith(color: colors.inkFixedSoft);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: text.titleMedium?.copyWith(color: colors.inkFixed),
          ),
          Text(state, style: soft),
          if (note != null) Text(note!, style: soft),
          const SizedBox(height: AppSpacing.s),
          SettingPills<T>(options: options, value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
