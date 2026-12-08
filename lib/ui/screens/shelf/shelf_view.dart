import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/mug.dart';
import '../../../theme/app_theme.dart';
import '../../catalog_scope.dart';
import '../../collection_scope.dart';
import '../../motion/pop_up.dart';
import '../../widgets/catalog_pending.dart';
import 'plank.dart';
import 'shelf_empty.dart';
import 'shelf_mug.dart';
import 'shelf_order.dart';

/// The Shelf tab: the owned mugs standing on wooden planks, three to a plank
/// on a phone, in the order of the Sort setting. With none it shows
/// [ShelfEmpty].
///
/// Each plank is one lazy list row, so a long collection builds only the rows
/// on screen.
// TODO(design): the scene art behind the shelf belongs to the home header
// and comes with the scenery task. No scene assets are wired in yet.
// TODO(design): README "Not decided" 5 and 6: a quick "I own it" action on the
// shelf side (long press, or only on the detail screen)? The prototype has
// none, so tap opens the detail and nothing else.
class ShelfView extends StatelessWidget {
  const ShelfView({super.key});

  /// Mugs per plank on a phone.
  static const int phoneColumns = 3;

  /// Below this width a plank holds [phoneColumns] mugs. Wider screens fit more.
  static const double phoneWidth = 600;
  static const double _targetCell = 160;
  static const double _gap = 10;

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    if (catalog == null) return CatalogPending(state: state);

    final collection = CollectionScope.of(context);
    final mugs = sortedOwnedMugs(
      catalog.mugs,
      collection.isOwned,
      collection.settings.sort,
    );
    if (mugs.isEmpty) return const ShelfEmpty();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width < phoneWidth
            ? phoneColumns
            : (width ~/ _targetCell).clamp(phoneColumns, 6);
        final cell =
            (width - 2 * AppSpacing.m - (columns - 1) * _gap) / columns;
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
