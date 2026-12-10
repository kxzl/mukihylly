// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/app_settings.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import 'overview_stats.dart';
import 'price_tag.dart';
import 'printed.dart';

/// True when at least one owned mug has a value, so the fine print about
/// values has something to say.
bool hasAnyValue(OverviewStats stats) => stats.owned > stats.noValue;

/// The worth of the collection, printed flat: the label, the amount big in
/// the hand font and, only when some owned mug has a value, the fine print
/// (how many values come from the rough guide, how many mugs have none). A
/// blank price tag stands beside the amount ([OverviewPriceTag]); the text
/// is on the page and never moves. The amount is one line that shrinks to
/// fit.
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
    final small = printedMeta(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: AppSpacing.m,
          children: [
            Expanded(
              // One reading: the label, then the amount.
              child: Semantics(
                container: true,
                label: printedLabel(Strings.overviewWorth, big),
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.xs,
                  children: [
                    Text(
                      Strings.overviewWorth,
                      style: text.labelLarge!.copyWith(color: c.ink),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        big,
                        maxLines: 1,
                        style: text.displayLarge!.copyWith(color: c.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const StandUp(depth: BookDepth.floor, child: OverviewPriceTag()),
          ],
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
    );
  }
}
