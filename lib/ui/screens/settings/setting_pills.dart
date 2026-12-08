// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// One pill of a [SettingPills]: a [value], its [label] and whether it can be
/// picked yet.
class PillOption<T> {
  const PillOption(this.value, this.label, {this.enabled = true});

  final T value;

  /// The text on the pill. It comes from `lib/strings.dart`.
  final String label;
  final bool enabled;
}

/// Inline pills for a setting with two to four choices (style guide section
/// 11). Exactly one pill is selected. They sit on a sticky note, so they use
/// the fixed inks that stay readable in both themes.
// TODO(design): the prototype draws these as one joined segmented control.
// These are separate pills that wrap on a narrow phone.
class SettingPills<T> extends StatelessWidget {
  const SettingPills({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<PillOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final labelStyle = Theme.of(context).textTheme.labelLarge;
    final side = BorderSide(color: colors.pencilFixed, width: 2);
    return Wrap(
      spacing: AppSpacing.s,
      runSpacing: AppSpacing.xs,
      children: [
        for (final option in options)
          ChoiceChip(
            label: Text(option.label),
            labelStyle: labelStyle?.copyWith(
              color: option.enabled ? colors.inkFixed : colors.inkFixedSoft,
            ),
            showCheckmark: false,
            backgroundColor: colors.cream,
            selectedColor: colors.tintLavender,
            disabledColor: colors.cream,
            side: side,
            shape: const StadiumBorder(),
            selected: option.value == value,
            onSelected: option.enabled ? (_) => onChanged(option.value) : null,
          ),
      ],
    );
  }
}
