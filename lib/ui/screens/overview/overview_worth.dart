// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/app_settings.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../pencil/pencil.dart';
import '../settings/setting_text.dart' show settingLabel;
import 'overview_stats.dart';

/// True when at least one owned mug has a value, so the fine print about
/// values has something to say.
bool hasAnyValue(OverviewStats stats) => stats.owned > stats.noValue;

/// The worth of the collection on one lamp note: the label, the amount in
/// the hand font and, only when some owned mug has a value, the fine print
/// (how many values come from the rough guide, how many mugs have none).
/// The note is not a button; the amount is one line that shrinks to fit.
class OverviewWorth extends StatelessWidget {
  const OverviewWorth({super.key, required this.stats, required this.currency});

  final OverviewStats stats;
  final DisplayCurrency currency;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = context.pencil.colors;
    final big = stats.total > 0
        ? Strings.overviewAbout(Strings.money(stats.total, currency))
        : Strings.overviewNoWorth;
    final small = text.bodyMedium!.copyWith(color: c.noteInkSoft);
    return PencilNote(
      tint: PencilTint.lamp,
      index: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          // One reading: the label, then the amount.
          Semantics(
            container: true,
            label: settingLabel(Strings.overviewWorth, big),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xs,
              children: [
                Text(
                  Strings.overviewWorth,
                  style: text.labelLarge!.copyWith(color: c.noteInk),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    big,
                    maxLines: 1,
                    style: text.displayLarge!.copyWith(color: c.noteInk),
                  ),
                ),
              ],
            ),
          ),
          if (hasAnyValue(stats)) ...[
            Text(
              Strings.overviewFromGuide(stats.fromGuide, stats.owned),
              style: small,
            ),
            Text(Strings.overviewNoValue(stats.noValue), style: small),
            Text(Strings.overviewNote, style: small),
          ],
        ],
      ),
    );
  }
}
