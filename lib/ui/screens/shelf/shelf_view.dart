import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/collection_store.dart';
import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../catalog_scope.dart';
import '../../collection_scope.dart';
import '../../motion/pop_up.dart';
import '../../widgets/catalog_pending.dart';
import '../../widgets/long_press_hint.dart';
import 'plank.dart';
import 'shelf_empty.dart';
import 'shelf_mug.dart';
import 'shelf_order.dart';

/// The Shelf tab: the owned mugs standing on wooden planks, three to a plank
/// on a phone, in the order of the Sort setting. With none it shows
/// [ShelfEmpty].
///
/// It can be filtered to one series (from an Overview series bar): a chip
/// above the planks names the series and clears the filter.
///
/// Each plank is one lazy list row, so a long collection builds only the rows
/// on screen.
// TODO(design): the scene art behind the shelf belongs to the home header
// and comes with the scenery task. No scene assets are wired in yet.
class ShelfView extends StatefulWidget {
  const ShelfView({super.key, this.series});

  /// The series the shelf starts filtered to, or null for every mug.
  final String? series;

  /// Mugs per plank on a phone.
  static const int phoneColumns = 3;

  /// Below this width a plank holds [phoneColumns] mugs. Wider screens fit more.
  static const double phoneWidth = 600;
  static const double _targetCell = 160;
  static const double _gap = 10;

  @override
  State<ShelfView> createState() => _ShelfViewState();
}

class _ShelfViewState extends State<ShelfView> {
  late String? _series = widget.series;

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    if (catalog == null) return CatalogPending(state: state);

    final collection = CollectionScope.of(context);
    final owned = sortedOwnedMugs(
      catalog.mugs,
      collection.isOwned,
      collection.settings.sort,
    );
    final series = _series;
    if (owned.isEmpty && series == null) return const ShelfEmpty();
    final mugs = series == null
        ? owned
        : [
            for (final mug in owned)
              if (mug.series == series) mug,
          ];

    return Column(
      children: [
        if (series != null)
          _SeriesFilterBar(
            series: series,
            onClear: () => setState(() => _series = null),
          ),
        Expanded(
          child: mugs.isEmpty
              ? const Center(child: Text(Strings.shelfSeriesEmpty))
              : Column(
                  children: [
                    const LongPressHint(),
                    Expanded(
                      child: _Planks(mugs: mugs, collection: collection),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// The chip that says which series the shelf shows, and clears the filter.
class _SeriesFilterBar extends StatelessWidget {
  const _SeriesFilterBar({required this.series, required this.onClear});

  final String series;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.xs,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: InputChip(
          key: const ValueKey('series-filter'),
          label: Text(Strings.shelfSeriesFilter(series)),
          deleteButtonTooltipMessage: Strings.shelfSeriesClear,
          onPressed: onClear,
          onDeleted: onClear,
        ),
      ),
    );
  }
}

/// The planks of [mugs], one lazy list row per plank.
class _Planks extends StatelessWidget {
  const _Planks({required this.mugs, required this.collection});

  final List<Mug> mugs;
  final CollectionState collection;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width < ShelfView.phoneWidth
            ? ShelfView.phoneColumns
            : (width ~/ ShelfView._targetCell).clamp(ShelfView.phoneColumns, 6);
        final cell =
            (width - 2 * AppSpacing.m - (columns - 1) * ShelfView._gap) /
            columns;
        final mugSize = math.max(48.0, math.min(cell * 0.7, 112.0));
        final rows = (mugs.length + columns - 1) ~/ columns;
        return PopUpScope(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: AppSpacing.s),
            itemCount: rows,
            itemBuilder: (context, row) {
              final from = row * columns;
              final to = math.min(from + columns, mugs.length);
              return _PlankRow(
                key: ValueKey('plank-${mugs[from].id}'),
                columns: columns,
                mugSize: mugSize,
                mugs: mugs.sublist(from, to),
                copies: [
                  for (final mug in mugs.sublist(from, to))
                    1 + (collection.entryOf(mug.id)?.duplicates ?? 0),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// One plank with up to [columns] mugs on it. The plank is behind the mug
/// pictures and under their name tags.
class _PlankRow extends StatelessWidget {
  const _PlankRow({
    super.key,
    required this.columns,
    required this.mugSize,
    required this.mugs,
    required this.copies,
  });

  final int columns;
  final double mugSize;
  final List<Mug> mugs;
  final List<int> copies;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.m),
      child: Stack(
        children: [
          const Positioned(
            left: 6,
            right: 6,
            bottom: 0,
            height: Plank.height,
            child: Plank(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: ShelfView._gap,
              children: [
                for (var i = 0; i < columns; i++)
                  Expanded(
                    child: i < mugs.length
                        ? ShelfMug(
                            key: ValueKey(mugs[i].id),
                            mug: mugs[i],
                            size: mugSize,
                            copies: copies[i],
                            column: i,
                          )
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
