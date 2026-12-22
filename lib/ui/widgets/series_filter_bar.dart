// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';

/// The chip that says which series a list shows, and clears the filter.
class SeriesFilterBar extends StatelessWidget {
  const SeriesFilterBar({
    super.key,
    required this.catalog,
    required this.series,
    required this.onClear,
  });

  final Catalog catalog;

  /// The English series name; the chip says the catalog's local one.
  final String series;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final local =
        [
          for (final mug in catalog.mugs)
            if (mug.series == series) mug.localSeries ?? series,
        ].firstOrNull ??
        series;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        // A selected chip: it stands, and tapping it takes the filter off.
        child: Tooltip(
          message: Strings.shelfSeriesClear,
          excludeFromSemantics: true,
          child: PencilChip(
            key: const ValueKey('series-filter'),
            label: Strings.shelfSeriesFilter(local),
            selected: true,
            // The series is the point of the list: all of its name.
            maxLines: 3,
            onSelected: (_) => onClear(),
          ),
        ),
      ),
    );
  }
}
