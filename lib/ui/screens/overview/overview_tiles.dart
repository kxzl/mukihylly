// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/app_settings.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../motion/pop_up.dart';
import '../../pencil/pencil.dart';
import '../settings/setting_text.dart'
    show settingHeading, settingState, settingTitle;
import 'overview_stats.dart';
import 'series_bar.dart';

/// True when the text is so large that two tiles side by side cannot hold a
/// word of a label: the tiles then stand one under the other.
bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(AppTextSizes.bodySmall) >
    AppTextSizes.bodySmall * 1.4;

/// The six number tiles and the fine print under them, as in the prototype:
/// the worth tile, owned and copies, wishlist and not yet owned, the catalog.
class OverviewTiles extends StatelessWidget {
  const OverviewTiles({
    super.key,
    required this.stats,
    required this.currency,
    required this.onOpenShelf,
    required this.onOpenMissing,
    required this.onOpenWishlist,
    required this.onComingLater,
  });

  final OverviewStats stats;
  final DisplayCurrency currency;

  /// Owned and copies open the shelf.
  final VoidCallback onOpenShelf;

  /// Not yet owned and the catalog open the Not yet owned tab.
  final VoidCallback onOpenMissing;

  /// The Wishlist tile opens Not yet owned with the Wishlist chip on (owner
  /// decisions 2026-12-08, Q8 and Q16: no screen of its own).
  final VoidCallback onOpenWishlist;

  /// For the tile whose target is not built yet (worth).
  final VoidCallback onComingLater;

  @override
  Widget build(BuildContext context) {
    // The snapped palette: appColors blends through the theme fade and would
    // record a new picture on every frame of it.
    final colors = context.pencil.colors;
    final soft = colors.inkSoft;
    final text = Theme.of(context).textTheme;
    final stacked = _largeText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.m,
      children: [
        PopUp(
          child: NumberTile(
            index: 0,
            big: stats.total > 0
                ? Strings.overviewAbout(Strings.money(stats.total, currency))
                : Strings.overviewNoWorth,
            label: Strings.overviewWorth,
            accent: colors.lamp,
            wide: true,
            onTap: onComingLater,
          ),
        ),
        ..._pair(stacked, [
          NumberTile(
            index: 1,
            big: Strings.number(stats.owned),
            label: Strings.overviewOwned,
            accent: colors.spruce,
            onTap: onOpenShelf,
          ),
          NumberTile(
            index: 2,
            big: Strings.number(stats.copies),
            label: Strings.overviewCopies,
            accent: colors.lavender,
            onTap: onOpenShelf,
          ),
        ]),
        ..._pair(stacked, [
          NumberTile(
            index: 3,
            big: Strings.number(stats.wishlist),
            label: Strings.overviewWishlist,
            accent: colors.pencil,
            onTap: onOpenWishlist,
          ),
          NumberTile(
            index: 4,
            big: Strings.number(stats.notOwned),
            label: Strings.overviewNotOwned,
            accent: colors.lamp,
            onTap: onOpenMissing,
          ),
        ]),
        PopUp(
          child: NumberTile(
            index: 5,
            big: Strings.number(stats.catalog),
            label: Strings.overviewCatalog,
            accent: colors.spruce,
            onTap: onOpenMissing,
          ),
        ),
        DefaultTextStyle.merge(
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: soft),
          child: Column(
            children: [
              Text(Strings.overviewFromGuide(stats.fromGuide, stats.owned)),
              Text(Strings.overviewNoValue(stats.noValue)),
              Text(Strings.overviewNote),
            ],
          ),
        ),
      ],
    );
  }

  /// Two tiles side by side, as tall as the taller one; at large text sizes
  /// one under the other.
  List<Widget> _pair(bool stacked, List<Widget> tiles) => stacked
      ? [for (final t in tiles) PopUp(child: t)]
      : [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.m,
              children: [
                for (final t in tiles) Expanded(child: PopUp(child: t)),
              ],
            ),
          ),
        ];
}

/// A paper card with a big number, a label and a small hatched swatch of
/// [accent]. Tapping it calls [onTap]. [index] seeds its cut and tilt.
class NumberTile extends StatelessWidget {
  const NumberTile({
    super.key,
    required this.big,
    required this.label,
    required this.accent,
    required this.onTap,
    this.index = 0,
    this.wide = false,
  });

  final String big;
  final String label;

  /// A kit palette colour for the swatch.
  final Color accent;
  final int index;

  /// The one wide tile has a bigger number.
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ink = context.pencil.colors.ink;
    return PencilCard(
      index: index,
      onTap: onTap,
      semanticLabel: label,
      // One button: the card reads its label, then the number. The label text
      // is left out of the merge, so it is not read twice.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.xs,
        children: [
          // One line that shrinks to fit, so a long amount or a large text
          // size never wraps a number or runs off the card.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              big,
              maxLines: 1,
              style: (wide ? text.displayLarge : text.displayMedium)!.copyWith(
                color: ink,
              ),
            ),
          ),
          ExcludeSemantics(
            child: Text(label, style: text.labelLarge!.copyWith(color: ink)),
          ),
          SizedBox(
            width: 44,
            child: PencilBar(color: accent, height: 12, seed: index + 2),
          ),
        ],
      ),
    );
  }
}

/// The heading above the series list, in the section title style shared
/// with Settings and Scenery (hand lettering, ink).
class SeriesHeading extends StatelessWidget {
  const SeriesHeading({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(Strings.overviewSeries, style: settingHeading(context)),
    );
  }
}

/// One series on a paper card: its name, "N of M", and a pencil bar.
class SeriesRow extends StatelessWidget {
  const SeriesRow({
    super.key,
    required this.progress,
    required this.color,
    required this.onTap,
    this.index = 0,
  });

  final SeriesProgress progress;

  /// A kit palette colour for the filled part of the bar.
  final Color color;

  /// Opens the shelf filtered to this series.
  final VoidCallback onTap;

  /// Its place in the list: seeds the cut and the tilt.
  final int index;

  @override
  Widget build(BuildContext context) {
    final count = Strings.overviewSeriesCount(progress.owned, progress.total);
    return PencilCard(
      index: index,
      onTap: onTap,
      semanticLabel: progress.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.s,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.s,
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(progress.name, style: settingTitle(context)),
                ),
              ),
              Text(count, style: settingState(context)),
            ],
          ),
          PencilBar(color: color, fraction: progress.fraction, seed: index),
        ],
      ),
    );
  }
}
