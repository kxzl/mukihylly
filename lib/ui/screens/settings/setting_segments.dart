// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';

/// One segment of a [SettingSegments]: a [value], its [label] and whether it
/// can be picked yet.
class SegmentOption<T> {
  const SegmentOption(this.value, this.label, {this.enabled = true});

  final T value;

  /// The text on the segment. It comes from `lib/strings.dart`.
  final String label;
  final bool enabled;
}

/// A group of pencil chips for a setting with two to four choices (owner
/// decision Q17). Exactly one chip is selected: a tap on it again changes
/// nothing. The chips sit in a row and wrap to a second line when a label is
/// long or the text is large, so nothing is clipped.
///
/// With [enabled] false the whole group is faint and cannot be changed.
class SettingSegments<T> extends StatelessWidget {
  const SettingSegments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.selectedTint,
  });

  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;

  /// The wash of the selected chip, for a group on a lavender note (the
  /// default wash is lavender too). From `context.pencil.colors`.
  final Color? selectedTint;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.s,
      runSpacing: AppSpacing.s,
      children: [
        for (var i = 0; i < options.length; i++)
          SettingSegment(
            label: options[i].label,
            selected: options[i].value == value,
            enabled: enabled && options[i].enabled,
            index: i,
            selectedTint: selectedTint,
            onTap: () => onChanged(options[i].value),
          ),
      ],
    );
  }
}

/// One chip of the group. A chip that cannot be picked is covered by a flat,
/// see-through sheet of card paper (no opacity layer) and ignores taps.
class SettingSegment extends StatelessWidget {
  const SettingSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.index = 0,
    this.selectedTint,
  });

  final String label;
  final bool selected;

  /// See [SettingSegments.selectedTint].
  final Color? selectedTint;
  final bool enabled;
  final VoidCallback onTap;

  /// The place in the group: seeds the cut of the chip.
  final int index;

  @override
  Widget build(BuildContext context) {
    final chip = PencilChip(
      label: label,
      selected: selected,
      index: index,
      selectedTint: selectedTint,
      onSelected: enabled ? (_) => onTap() : null,
    );
    if (enabled) return chip;
    return Stack(
      children: [
        chip,
        Positioned.fill(
          child: IgnorePointer(
            child: ColoredBox(
              color: context.pencil.colors.card.withValues(alpha: .6),
            ),
          ),
        ),
      ],
    );
  }
}
