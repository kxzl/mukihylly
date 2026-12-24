import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../l10n/l10n.dart';
import '../../logic/series.dart';
import '../../models/catalog.dart';
import '../../models/collection_entry.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../book/book.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../ui_scale.dart';
import '../widgets/add_mug.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/toggle_mark.dart';
import '../widgets/unread_card.dart';
import 'overview/printed.dart';
import 'series/missing_mug_card.dart';
import 'series/series_mug.dart';
import 'shelf/shelf_view.dart';

/// One whole series on the shelf: every mug of it in its own place, by year,
/// whether the user has it or not. A mug they have stands in full colour with
/// a tick; a missing one is a pale picture in a dashed line. A tap on a mug
/// opens its page; a tap on a missing one opens a card with "I have it".
///
/// Over [filterFrom] mugs there is a button that shows only the missing ones,
/// and in its place the way back to all.
class SeriesScreen extends StatefulWidget {
  const SeriesScreen({super.key, required this.series});

  /// The English name of the series: its key in the catalog.
  final String series;

  /// The longest series without the button "Show only the missing".
  static const int filterFrom = 12;

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen> {
  // Sorted again only for a new catalog or language.
  (Catalog, String)? _for;
  List<Mug> _mugs = const [];

  /// The mugs that were missing when "Show only the missing" was tapped, or
  /// null for all. A mug marked since stays in its place, with its tick.
  Set<String>? _onlyMissing;

  /// Whether the line that explains the signs shows, and the button of a long
  /// series. Once on, they stay: nothing over the shelf comes or goes under
  /// the finger that marks the last mug.
  bool _signs = false;

  /// The rows built so far: one whose mugs did not change is the same widget
  /// again, so a mark rebuilds only its own row.
  final Map<int, ({int signature, Widget row})> _rows = {};

  void _read(Catalog catalog) {
    final next = (catalog, L10n.language);
    if (next == _for) return;
    _for = next;
    _mugs = mugsOfSeries(catalog, widget.series);
    _rows.clear();
  }

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    if (catalog != null) _read(catalog);
    if (catalog == null || _mugs.isEmpty) {
      return BookPage(
        pageKey: 'series:${widget.series}',
        crease: BookCrease.low,
        header: BookHeader(title: widget.series, back: true),
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: catalog == null
                ? CatalogPending(state: state)
                : const _NotFound(),
          ),
        ],
      );
    }

    final collection = CollectionScope.of(context);
    final store = CollectionScope.storeOf(context);
    // The saved mugs could not be read: which ones the user has is not known,
    // so the page does not say that any is missing.
    final unknown = store.readOnly && !store.moveFailed;
    final owned = _mugs.where((m) => collection.isOwned(m.id)).length;
    final missing = _mugs.length - owned;
    if (missing > 0) _signs = true;
    final only = unknown ? null : _onlyMissing;
    final shown = only == null
        ? _mugs
        : [
            for (final mug in _mugs)
              if (only.contains(mug.id)) mug,
          ];
    final roomy = UiScale.isRoomy(context);
    return BookPage(
      pageKey: 'series:${widget.series}',
      crease: BookCrease.low,
      wideFloor: true,
      compact: roomy,
      front: !roomy,
      header: BookHeader(
        title: _mugs.first.localSeries ?? widget.series,
        back: true,
      ),
      slivers: [
        const SliverToBoxAdapter(child: UnreadCard()),
        SliverPadding(
          padding: printedSides(
            top: roomy ? AppSpacing.sm : AppSpacing.m,
            bottom: AppSpacing.m,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    unknown
                        ? Strings.mugCount(_mugs.length)
                        : missing > 0
                        ? Strings.seriesCount(owned, _mugs.length)
                        : owned == 1
                        ? Strings.youHaveIt
                        : Strings.seriesAll(owned),
                    style: context.pencil.sectionTitle,
                  ),
                ),
                if (_signs && !unknown) const SeriesSigns(),
                if (_signs &&
                    !unknown &&
                    _mugs.length > SeriesScreen.filterFrom)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: BookTokens.floorColumn,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: _filterButton(collection, missing),
                      ),
                    ),
                  ),
                if (only != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      Strings.onlyMissingShown,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverLayoutBuilder(
          builder: (context, constraints) => _shelf(
            shown,
            collection,
            constraints.crossAxisExtent,
            roomy: roomy,
            unknown: unknown,
          ),
        ),
      ],
    );
  }

  /// "Show only the missing", or the way back to all in the same place.
  Widget _filterButton(CollectionState collection, int missing) {
    final all = _onlyMissing != null;
    return PencilButton(
      key: const ValueKey('series-filter'),
      label: all ? Strings.seeWholeSeries : Strings.showOnlyMissing,
      glyph: all ? null : PencilGlyph.missing,
      glyphSize: AppIconSizes.small,
      stackGlyph: false,
      primary: false,
      maxLines: 3,
      tight: true,
      onPressed: !all && missing == 0
          ? null
          : () => setState(
              () => _onlyMissing = all
                  ? null
                  : {
                      for (final mug in _mugs)
                        if (!collection.isOwned(mug.id)) mug.id,
                    },
            ),
    );
  }

  Widget _shelf(
    List<Mug> mugs,
    CollectionState collection,
    double width, {
    required bool roomy,
    required bool unknown,
  }) {
    final columns = ShelfView.columnsFor(
      width,
      roomy: roomy,
      large: ShelfView.largeScreen(context),
    );
    final size = ShelfView.mugSizeFor(width, columns);
    return SliverList.builder(
      itemCount: (mugs.length + columns - 1) ~/ columns,
      itemBuilder: (context, index) {
        final from = index * columns;
        final here = mugs.sublist(from, math.min(from + columns, mugs.length));
        final looks = [
          for (final mug in here)
            SeriesMugLook.of(collection.entryOf(mug.id), unknown: unknown),
        ];
        final signature = Object.hash(
          columns,
          size,
          Object.hashAll([for (final mug in here) mug.id]),
          Object.hashAll(looks),
        );
        final kept = _rows[index];
        if (kept != null && kept.signature == signature) return kept.row;
        final row = StepRow(
          key: ValueKey('series-step-${here.first.id}'),
          row: index,
          standing: [
            for (var i = 0; i < columns; i++)
              i < here.length
                  ? SeriesMugPiece(
                      key: ValueKey(here[i].id),
                      mug: here[i],
                      size: size,
                      look: looks[i],
                      onTap: () => _open(here[i]),
                    )
                  : SizedBox(height: size),
          ],
          printed: [
            for (var i = 0; i < columns; i++)
              i < here.length
                  ? SeriesMugName(mug: here[i], onTap: () => _open(here[i]))
                  : const SizedBox.shrink(),
          ],
        );
        _rows[index] = (signature: signature, row: row);
        return row;
      },
    );
  }

  /// The page of a mug the user has; for a missing one the card first.
  Future<void> _open(Mug mug) async {
    final store = CollectionScope.storeOf(context);
    if (store.value.isOwned(mug.id)) {
      await AppRoutes.openMug(context, mug.id);
      return;
    }
    final choice = await showMissingMugCard(context, mug);
    if (choice == null || !mounted) return;
    switch (choice) {
      case MissingMugChoice.have:
        toggleMark(
          context,
          mug.id,
          Mark.owned,
          undo: true,
          message: Strings.toastOwnedName(mug.localName),
          joints: mug.nameJoints,
        );
      case MissingMugChoice.want:
        toggleMark(context, mug.id, Mark.wishlist, undo: true);
      case MissingMugChoice.unwant:
        removeMark(context, mug.id);
      case MissingMugChoice.more:
        await AppRoutes.openMug(context, mug.id);
    }
  }
}

/// The series is not in the catalog (an update took it out).
class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.m,
        children: [
          Text(
            Strings.seriesNotFound,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          PencilButton(
            key: const ValueKey('not-found-find'),
            label: Strings.findMug,
            glyph: PencilGlyph.search,
            onPressed: () => openFindByName(context),
          ),
        ],
      ),
    ),
  );
}
