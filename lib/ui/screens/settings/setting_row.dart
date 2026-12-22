// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import 'setting_segments.dart';
import 'setting_text.dart';

/// A row of a settings group that holds its choices inline: the title, a line
/// that says what the current choice means, an optional [note], and the
/// chip group.
class SettingRow<T> extends StatelessWidget {
  const SettingRow({
    super.key,
    this.state,
    required this.options,
    required this.value,
    required this.onChanged,
    this.title,
    this.note,
  });

  /// The row title, or null when the page's title already names the row.
  final String? title;

  /// What the current choice means, like "Follows my phone", or null when the
  /// chips say it (text size, language).
  final String? state;

  /// A small extra line under [state], or null.
  final String? note;
  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final soft = settingState(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A heading: a screen reader can jump from group to group.
        if (title != null)
          Semantics(
            header: true,
            child: Text(title!, style: settingTitle(context)),
          ),
        if (state != null) Text(state!, style: soft),
        if (note != null) Text(note!, style: soft),
        const SizedBox(height: AppSpacing.s),
        SettingSegments<T>(
          options: options,
          value: value,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
