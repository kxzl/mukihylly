// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/app_settings.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/pop_up.dart';
import 'overview_stats.dart';

/// The six number tiles and the fine print under them, as in the prototype:
/// the worth tile, owned and copies, wishlist and not yet owned, the catalog.
class OverviewTiles extends StatelessWidget {
  const OverviewTiles({
    super.key,
    required this.stats,
    required this.currency,
    required this.onOpenShelf,
    required this.onOpenMissing,
    required this.onComingLater,
  });

  final OverviewStats stats;
  final DisplayCurrency currency;

  /// Owned and copies open the shelf.
  final VoidCallback onOpenShelf;

  /// Not yet owned and the catalog open the Not yet owned tab.
  final VoidCallback onOpenMissing;

  /// For the tiles whose target is not built yet (worth, wishlist).
  // Owner decisions 2026-12-08, Q8 and Q16: the Wishlist tile is separate from
  // Not yet owned and counts only wishlist mugs. The wishlist has no screen of
  // its own: its target will be Not yet owned with the Wishlist filter chip,
  // so until that chip exists the tile says "Coming later".
  final VoidCallback onComingLater;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.m,
      children: [
        PopUp(
          child: NumberTile(
            big: stats.total > 0
                ? Strings.overviewAbout(Strings.money(stats.total, currency))
                : Strings.overviewNoWorth,
            label: Strings.overviewWorth,
            fill: colors.lamp,
            ink: colors.inkFixed,
            wide: true,
            onTap: onComingLater,
          ),
        ),
        _pair(
          NumberTile(
            big: Strings.number(stats.owned),
            label: Strings.overviewOwned,
            fill: colors.primary,
            ink: colors.onPrimary,
            onTap: onOpenShelf,
          ),
          NumberTile(
            big: Strings.number(stats.copies),
            label: Strings.overviewCopies,
            fill: colors.tintLavender,
            ink: colors.inkFixed,
            onTap: onOpenShelf,
          ),
        ),
        _pair(
          NumberTile(
            big: Strings.number(stats.wishlist),
            label: Strings.overviewWishlist,
            fill: colors.tintHeart,
            ink: colors.inkFixed,
            onTap: onComingLater,
          ),
          NumberTile(
            big: Strings.number(stats.notOwned),
            label: Strings.overviewNotOwned,
            fill: colors.tintLamp,
            ink: colors.inkFixed,
            onTap: onOpenMissing,
          ),
        ),
        PopUp(
          child: NumberTile(
            big: Strings.number(stats.catalog),
            label: Strings.overviewCatalog,
            fill: colors.tintSpruce,
            ink: colors.inkFixed,
            onTap: onOpenMissing,
          ),
        ),
        DefaultTextStyle.merge(
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: colors.inkSoft),
          child: Column(
            children: [
              Text(Strings.overviewFromGuide(stats.fromGuide, stats.owned)),
              Text(Strings.overviewNoValue(stats.noValue)),
              const Text(Strings.overviewNote),
            ],
          ),
        ),
      ],
    );
  }

  /// Two tiles side by side, as tall as the taller one.
  Widget _pair(Widget left, Widget right) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.m,
      children: [
        Expanded(child: PopUp(child: left)),
        Expanded(child: PopUp(child: right)),
      ],
    ),
  );
}

/// A sticker with a big number and a label. Tapping it calls [onTap].
class NumberTile extends StatelessWidget {
  const NumberTile({
    super.key,
    required this.big,
    required this.label,
    required this.fill,
    required this.ink,
    required this.onTap,
    this.wide = false,
  });

  final String big;
  final String label;
  final Color fill;
  final Color ink;

  /// The one wide tile has a bigger number.
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: fill,
      elevation: AppSticker.elevation,
      shape: context.appSticker.cardShape,
      clipBehavior: Clip.none,
      child: InkWell(
        customBorder: context.appSticker.cardShape,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.xs,
            children: [
              Text(
                big,
                style: (wide ? text.displayLarge : text.displayMedium)!
                    .copyWith(color: ink),
              ),
              Text(label, style: text.labelLarge!.copyWith(color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The heading above the series list.
class SeriesHeading extends StatelessWidget {
  const SeriesHeading({super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      Strings.overviewSeries,
      style: Theme.of(context).textTheme.titleMedium,
    );
  }
}

/// One series: its name, "N of M", and a flat bar.
class SeriesRow extends StatelessWidget {
  const SeriesRow({
    super.key,
    required this.progress,
    required this.color,
    required this.onTap,
  });

  final SeriesProgress progress;

  /// Colour of the filled part of the bar.
  final Color color;

  /// Opens the series. Its target does not exist yet.
  // TODO(design): a tap should filter the shelf by this series. There is no
  // series filter yet (README "Not decided" 1), so it shows "Coming later".
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    return Material(
      color: colors.card,
      elevation: AppSticker.elevation,
      shape: context.appSticker.cardShape,
      child: InkWell(
        customBorder: context.appSticker.cardShape,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.s,
            children: [
              Row(
                spacing: AppSpacing.s,
                children: [
                  Expanded(child: Text(progress.name, style: text.titleSmall)),
                  Text(
                    Strings.overviewSeriesCount(progress.owned, progress.total),
                    style: text.bodyMedium,
                  ),
                ],
              ),
              _Bar(fraction: progress.fraction, fill: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.fill});

  final double fraction;
  final Color fill;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card2,
        borderRadius: AppSticker.pillRadius,
      ),
      child: SizedBox(
        height: AppSpacing.sm,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FractionallySizedBox(
            widthFactor: fraction.clamp(0.0, 1.0),
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fill,
                borderRadius: AppSticker.pillRadius,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
