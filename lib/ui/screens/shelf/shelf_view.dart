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
import '../../pencil/pencil.dart';
import '../home_screen.dart';
import '../../widgets/long_press_hint.dart';
import '../../widgets/mug_picture.dart';
import 'shelf_empty.dart';
import 'shelf_mug.dart';
import 'shelf_order.dart';

/// The Shelf tab: the owned mugs standing on wooden planks ([PencilPlank]),
/// three to a plank on a phone, in the order of the Sort setting, each on a
/// paper card with a name tag. With none it shows [ShelfEmpty].
///
/// It can be filtered to one series (from an Overview series bar): a chip
/// above the planks names the series and clears the filter.
///
/// Each plank is one lazy list row, so a long collection builds only the rows
/// on screen.
///
/// The scene of the session shows behind the planks: [HomeScreen] puts it
/// behind the whole page.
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

  /// Space between one plank and the mug cards of the next. The cards of the
  /// next row start this far under the plank, and its badges reach up into it.
  static const double rowGap = 14;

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
              ? Center(child: Text(Strings.shelfSeriesEmpty))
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
        // A selected chip: tapping it takes the filter off.
        child: Tooltip(
          message: Strings.shelfSeriesClear,
          excludeFromSemantics: true,
          child: PencilChip(
            key: const ValueKey('series-filter'),
            label: Strings.shelfSeriesFilter(series),
            selected: true,
            onSelected: (_) => onClear(),
          ),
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

  /// The id of the mug added last: the one doodle on the screen (steam over
  /// it). The first of them on the shelf when several came the same day.
  String? _newest(List<Mug> mugs) {
    String? newest;
    DateTime? when;
    for (final mug in mugs) {
      final added = collection.entryOf(mug.id)?.added;
      if (added != null && (when == null || added.isAfter(when))) {
        newest = mug.id;
        when = added;
      }
    }
    return newest;
  }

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
        // The card fills the cell (up to 128 dp); the picture sits inside it.
        final mugSize = math.max(
          48.0,
          math.min(cell - 2 * ShelfMug.cardPad, 112.0),
        );
        final rows = (mugs.length + columns - 1) ~/ columns;
        final steamId = _newest(mugs);
        return PopUpScope(
          child: ListView.builder(
            // Room above the first row for the badges of its cards, and at
            // the foot for the nav strip that lies over the page.
            padding: EdgeInsets.only(
              top: AppSpacing.m,
              bottom: HomeNavInset.of(context),
            ),
            itemCount: rows,
            itemBuilder: (context, row) {
              final from = row * columns;
              final to = math.min(from + columns, mugs.length);
              return _PlankRow(
                key: ValueKey('plank-${mugs[from].id}'),
                columns: columns,
                mugSize: mugSize,
                first: from,
                mugs: mugs.sublist(from, to),
                steamId: steamId,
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

/// One plank with up to [columns] mug cards standing on it. The plank is
/// behind the cards, which overlap its top edge by 4 dp, and under their name
/// tags: it is as tall as the tags need, so a big text size grows the plank
/// and the row, and leaves no empty band under it.
class _PlankRow extends StatelessWidget {
  const _PlankRow({
    super.key,
    required this.columns,
    required this.mugSize,
    required this.first,
    required this.mugs,
    required this.copies,
    required this.steamId,
  });

  final int columns;
  final double mugSize;

  /// Index of the first mug of the row in the whole shelf.
  final int first;
  final List<Mug> mugs;
  final List<int> copies;

  /// The mug that gets the steam doodle, or null.
  final String? steamId;

  /// How far the cards overlap the top of the plank.
  static const double _overlap = 4;

  /// Plank left under the lowest tag.
  static const double _lip = 3;

  @override
  Widget build(BuildContext context) {
    // From the whole plank, so a neighbour never shares a colour (decision O).
    final slots = MugPicture.placeholderSlots(mugs);
    return Padding(
      padding: const EdgeInsets.only(bottom: ShelfView.rowGap),
      child: Stack(
        children: [
          Positioned(
            left: 6,
            right: 6,
            top: ShelfMug.cardSize(mugSize) - _overlap,
            bottom: 0,
            child: const PencilPlank(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.m,
              0,
              AppSpacing.m,
              _lip,
            ),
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
                            index: first + i,
                            steam: mugs[i].id == steamId,
                            placeholderSlot: slots[i],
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
