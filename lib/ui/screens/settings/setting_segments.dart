// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../theme/app_theme.dart';

/// One segment of a [SettingSegments]: a [value], its [label] and whether it
/// can be picked yet.
class SegmentOption<T> {
  const SegmentOption(this.value, this.label, {this.enabled = true});

  final T value;

  /// The text on the segment. It comes from `lib/strings.dart`.
  final String label;
  final bool enabled;
}

/// One joined segmented control for a setting with two to four choices (owner
/// decision Q17). Exactly one segment is selected. The segments share the
/// width equally and a label shrinks to fit, so the control never wraps on a
/// narrow phone. It sits on a settings note, so it uses the note inks. The
/// selected segment is lavender with fixed dark ink, as the chips are.
///
/// With [enabled] false the whole control is greyed and cannot be changed.
class SettingSegments<T> extends StatelessWidget {
  const SettingSegments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final List<SegmentOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;

  static const double _border = 2;
  static const Radius _outer = Radius.circular(AppRadii.m);
  static const Radius _inner = Radius.circular(AppRadii.m - _border);

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final line = colors.notePencil;
    final last = options.length - 1;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: line, width: _border),
        borderRadius: const BorderRadius.all(_outer),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0)
                VerticalDivider(
                  width: _border,
                  thickness: _border,
                  color: line,
                ),
              Expanded(
                child: SettingSegment(
                  label: options[i].label,
                  selected: options[i].value == value,
                  enabled: enabled && options[i].enabled,
                  radius: BorderRadius.horizontal(
                    left: i == 0 ? _inner : Radius.zero,
                    right: i == last ? _inner : Radius.zero,
                  ),
                  onTap: () => onChanged(options[i].value),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One segment: a flat fill and a label that shrinks instead of wrapping.
class SettingSegment extends StatelessWidget {
  const SettingSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.radius = BorderRadius.zero,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  /// The corners of the fill: round on the outer ends of the control only.
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final style = Theme.of(context).textTheme.labelLarge;
    // The selected fill is lavender with fixed dark ink. A segment that cannot
    // be picked turns faint: soft ink, and a see-through lavender.
    final fill = !selected
        ? null
        : enabled
        ? colors.lavender
        : colors.lavender.withValues(alpha: .4);
    final ink = !enabled
        ? colors.noteInkSoft
        : selected
        ? colors.inkFixed
        : colors.noteInk;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      excludeSemantics: true,
      label: label,
      onTap: enabled ? onTap : null,
      child: Material(
        type: fill == null ? MaterialType.transparency : MaterialType.canvas,
        color: fill,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tap),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: style?.copyWith(
                      color: ink,
                      fontWeight: selected
                          ? AppFontWeights.title
                          : AppFontWeights.label,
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
