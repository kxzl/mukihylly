import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/catalog.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../catalog_scope.dart';
import '../../pencil/pencil.dart';
import '../../widgets/mug_picture.dart';
import '../settings/setting_text.dart'
    show settingLabel, settingState, settingTitle;
import 'overview_stats.dart';

/// One series on a paper card: its name, "N of M", and a mini plank with one
/// small cut-paper mug per mug of the series in the series colour. A mug the
/// user owns is filled; one still missing is only the pencil outline. The
/// card is the button that opens the series on the shelf; the mugs are
/// decoration, so a screen reader gets the name and the count.
class SeriesRow extends StatelessWidget {
  const SeriesRow({
    super.key,
    required this.progress,
    required this.onTap,
    this.index = 0,
  });

  final SeriesProgress progress;

  /// Opens the shelf filtered to this series.
  final VoidCallback onTap;

  /// Its place in the list: seeds the cut and the tilt.
  final int index;

  /// The mini mug and the room it takes on the plank.
  static const double mugSize = 38;
  static const double _gap = AppSpacing.xs;
  static const double _plank = 10;

  @override
  Widget build(BuildContext context) {
    final count = Strings.overviewSeriesCount(progress.owned, progress.total);
    return PencilCard(
      index: index,
      onTap: onTap,
      semanticLabel: settingLabel(progress.name, count),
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
              ExcludeSemantics(
                child: Text(count, style: settingState(context)),
              ),
            ],
          ),
          ExcludeSemantics(child: _Planks(progress: progress)),
        ],
      ),
    );
  }
}

/// The mugs of a series in rows that fit the width, each row on its own
/// plank.
class _Planks extends StatelessWidget {
  const _Planks({required this.progress});

  final SeriesProgress progress;

  /// Filled or not, for every mug: the real list, or the counts alone.
  List<bool> get _have => progress.mugs.isNotEmpty
      ? [for (final m in progress.mugs) m.owned]
      : [for (var i = 0; i < progress.total; i++) i < progress.owned];

  /// Shape and pattern of mug [i], as on the shelf; plain without the list.
  (PencilMugShape, PencilMugPattern) _look(int i, Catalog? catalog) =>
      i < progress.mugs.length
      ? (
          MugPicture.shapeOf(progress.mugs[i].mug, catalog),
          MugPicture.patternOf(progress.mugs[i].mug, catalog),
        )
      : (PencilMugShape.values[i % 3], PencilMugPattern.plain);

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final color = MugPicture.placeholderColors(
      c,
    )[progress.slot % MugPicture.placeholderColorCount];
    final have = _have;
    final catalog = CatalogScope.of(context).catalog;
    return LayoutBuilder(
      builder: (context, box) {
        const cell = SeriesRow.mugSize + SeriesRow._gap;
        final perRow = math.max(
          1,
          ((box.maxWidth + SeriesRow._gap) / cell).floor(),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.xs,
          children: [
            for (var start = 0; start < have.length; start += perRow)
              _PlankRow(
                color: color,
                have: have.sublist(
                  start,
                  math.min(start + perRow, have.length),
                ),
                looks: [
                  for (
                    var i = start;
                    i < math.min(start + perRow, have.length);
                    i++
                  )
                    _look(i, catalog),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// One plank with its mugs standing on it, left to right.
class _PlankRow extends StatelessWidget {
  const _PlankRow({
    required this.color,
    required this.have,
    required this.looks,
  });

  final Color color;
  final List<bool> have;

  /// The shape and pattern of each mug, as on the shelf.
  final List<(PencilMugShape, PencilMugPattern)> looks;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.bottomCenter,
    children: [
      const PencilPlank(height: SeriesRow._plank, seed: 3),
      Padding(
        // The mugs stand on the plank's top edge.
        padding: const EdgeInsets.only(bottom: SeriesRow._plank - 3),
        child: Row(
          spacing: SeriesRow._gap,
          children: [
            for (var i = 0; i < have.length; i++)
              SizedBox.square(
                dimension: SeriesRow.mugSize,
                child: PencilMug(
                  // A missing mug is the outline only: no paper.
                  color: have[i] ? color : color.withValues(alpha: 0),
                  patternColor: have[i] ? null : color.withValues(alpha: 0),
                  shape: looks[i].$1,
                  pattern: looks[i].$2,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
