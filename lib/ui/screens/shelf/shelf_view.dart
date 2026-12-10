import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/collection_store.dart';
import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../catalog_scope.dart';
import '../../collection_scope.dart';
import '../../pencil/pencil.dart';
import '../../widgets/catalog_pending.dart';
import '../../widgets/long_press_hint.dart';
import 'home_gags.dart';
import 'shelf_empty.dart';
import 'shelf_mug.dart';
import 'shelf_order.dart';

/// The Shelf tab, as the slivers of its book page: the owned mugs standing
/// on steps, three to a step on a phone, in the order of the Sort setting,
/// the name of each printed under its step. With none it shows [ShelfEmpty].
///
/// It can be filtered to one series (from an Overview series bar): a chip
/// above the steps names the series and clears the filter.
///
/// Each step is one lazy list row ([ShelfRow], a `StandUp` of the floor), so a
/// long collection builds only the rows on screen, and a mark rebuilds only
/// the rows whose mugs it changed. The page ([BookPage]) owns the scroll and
/// the room at the foot: the rows add no bottom padding.
class ShelfView extends StatefulWidget {
  const ShelfView({super.key, this.series});

  /// The series the shelf starts filtered to, or null for every mug.
  final String? series;

  /// Mugs per step on a phone.
  static const int phoneColumns = HomeBookTokens.shelfPhoneColumns;

  /// Below this width a step holds [phoneColumns] mugs. Wider screens fit more.
  static const double phoneWidth = HomeBookTokens.shelfPhoneWidth;

  /// Space under a step and its names, before the next step.
  static const double rowGap = HomeBookTokens.shelfRowGap;

  /// The mugs of one step at page width [width]: [phoneColumns] on a phone.
  static int columnsFor(double width) => width < phoneWidth
      ? phoneColumns
      : (width ~/ HomeBookTokens.shelfTargetCell).clamp(phoneColumns, 6);

  /// The width and height of a mug picture on a page [width] wide with
  /// [columns] mugs to a step.
  static double mugSizeFor(double width, int columns) {
    final cell =
        (width - 2 * AppSpacing.m - (columns - 1) * HomeBookTokens.shelfGap) /
        columns;
    return math.max(
      HomeBookTokens.shelfMugMin,
      math.min(cell, HomeBookTokens.shelfMugMax),
    );
  }

  @override
  State<ShelfView> createState() => _ShelfViewState();
}

class _ShelfViewState extends State<ShelfView> {
  late String? _series = widget.series;

  /// The rows built so far, by row: a row whose mugs, copies, steam and
  /// size did not change is the same widget again, so Flutter skips it.
  final Map<int, ({int signature, Widget row})> _rows = {};

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    if (catalog == null) {
      return SliverToBoxAdapter(child: CatalogPending(state: state));
    }

    final collection = CollectionScope.of(context);
    final owned = sortedOwnedMugs(
      catalog.mugs,
      collection.isOwned,
      collection.settings.sort,
    );
    final series = _series;
    if (owned.isEmpty && series == null) {
      return const SliverToBoxAdapter(child: ShelfEmpty());
    }
    final mugs = series == null
        ? owned
        : [
            for (final mug in owned)
              if (mug.series == series) mug,
          ];

    return SliverMainAxisGroup(
      slivers: [
        if (series != null)
          SliverToBoxAdapter(
            child: _SeriesFilterBar(
              series: series,
              onClear: () => setState(() => _series = null),
            ),
          ),
        if (mugs.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.l),
              child: Center(child: Text(Strings.shelfSeriesEmpty)),
            ),
          )
        else ...[
          const SliverToBoxAdapter(child: LongPressHint()),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.m)),
          SliverLayoutBuilder(
            builder: (context, constraints) =>
                _rowList(mugs, collection, constraints.crossAxisExtent),
          ),
          // Where the cat may lie: a short step of its own under the last one.
          const SliverToBoxAdapter(child: CatPerch()),
        ],
      ],
    );
  }

  /// The id of the mug added last: the one doodle on the screen (steam over
  /// it). The first of them on the shelf when several came the same day.
  String? _newest(List<Mug> mugs, CollectionState collection) {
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

  Widget _rowList(List<Mug> mugs, CollectionState collection, double width) {
    final columns = ShelfView.columnsFor(width);
    final mugSize = ShelfView.mugSizeFor(width, columns);
    final rows = (mugs.length + columns - 1) ~/ columns;
    final steamId = _newest(mugs, collection);
    Widget row(int index) {
      final from = index * columns;
      final to = math.min(from + columns, mugs.length);
      final here = mugs.sublist(from, to);
      final copies = [
        for (final mug in here)
          1 + (collection.entryOf(mug.id)?.duplicates ?? 0),
      ];
      final signature = Object.hash(
        columns,
        mugSize,
        Object.hashAll([for (final mug in here) mug.id]),
        Object.hashAll(copies),
        steamId != null && here.any((m) => m.id == steamId),
      );
      final cached = _rows[index];
      if (cached != null && cached.signature == signature) return cached.row;
      final built = ShelfRow(
        key: ValueKey('plank-${here.first.id}'),
        columns: columns,
        mugSize: mugSize,
        row: index,
        mugs: here,
        steamId: steamId,
        copies: copies,
      );
      _rows[index] = (signature: signature, row: built);
      return built;
    }

    return SliverList.builder(
      itemCount: rows,
      itemBuilder: (context, index) => row(index),
    );
  }
}

/// The cat's spot (owner decision D8): a short step at the left end of the
/// shelf, under the last one, with the cat curled up on it. Nothing takes
/// room unless the page picked the spot, and the cat never lies on bare paper
/// or over a printed name.
class CatPerch extends StatelessWidget {
  const CatPerch({super.key});

  /// The perch is this wide and this high, the cat on it included.
  static const double stepWidth = 150;
  static const double height = 84;

  @override
  Widget build(BuildContext context) => const Align(
    alignment: AlignmentDirectional.centerStart,
    child: Padding(
      padding: EdgeInsets.only(left: AppSpacing.m),
      child: BookGag(
        spot: HomeGags.shelfCat,
        child: StandUp(
          depth: BookDepth.floor,
          child: SizedBox(
            width: stepWidth,
            height: height,
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: PencilPopUp.stepHeight,
                  child: PencilPlank(step: true, seed: 7),
                ),
                Positioned(
                  bottom: HomeBookTokens.stepFoot + 4,
                  child: PencilCritter(PencilCritterKind.catSleeping),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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
        // A selected chip: it stands, and tapping it takes the filter off.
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

/// One step with up to [columns] die-cut mugs standing on it, and the names
/// of the mugs printed under it. The step and the mugs are one standing piece
/// ([StandUp], floor depth, back to front by [row]); the names are text, so
/// they lie flat on the page and never move in 3D.
class ShelfRow extends StatelessWidget {
  const ShelfRow({
    super.key,
    required this.columns,
    required this.mugSize,
    required this.row,
    required this.mugs,
    required this.copies,
    required this.steamId,
  });

  /// The bird on the first step is the plan's size (48) times 1.3, and
  /// perches on the very end of the step, a little past the mugs' edge.
  static const Size birdSize = Size(62, 62);
  static const double birdOut = 4;

  /// How much higher than the token the mugs' feet stand: the slot line
  /// sits in the middle of the step's top face, not on its crease.
  static const double footLift = 6;

  final int columns;
  final double mugSize;

  /// The row's place from the top of the shelf: its stand-up order, and the
  /// first row may hold the bird's spot.
  final int row;
  final List<Mug> mugs;
  final List<int> copies;

  /// The mug that gets the steam doodle, or null.
  final String? steamId;

  @override
  Widget build(BuildContext context) {
    const step = PencilPopUp.stepHeight;
    const stepShadow = StepContactShadow.height;
    const footLift = ShelfRow.footLift;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        0,
        AppSpacing.m,
        ShelfView.rowGap,
      ),
      child: Column(
        children: [
          StandUp(
            depth: BookDepth.floor,
            order: row,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // A flat shadow on the floor under the step's front lip.
                Positioned(
                  left: 6 - AppSpacing.m + 2,
                  right: 6 - AppSpacing.m + 2,
                  bottom: 0,
                  height: stepShadow,
                  child: const StepContactShadow(),
                ),
                // The step lies under the mugs' feet and reaches 6 dp from
                // the page edges, past the mugs' own margin.
                Positioned(
                  left: 6 - AppSpacing.m,
                  right: 6 - AppSpacing.m,
                  bottom: stepShadow,
                  height: step,
                  child: PencilPlank(step: true, seed: 5 + row % 3),
                ),
                Padding(
                  padding: const EdgeInsets.only(
                    bottom: HomeBookTokens.stepFoot + stepShadow + footLift,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: HomeBookTokens.shelfGap,
                    children: [
                      for (var i = 0; i < columns; i++)
                        Expanded(
                          child: i < mugs.length
                              ? ShelfMug(
                                  key: ValueKey(mugs[i].id),
                                  mug: mugs[i],
                                  size: mugSize,
                                  copies: copies[i],
                                  steam: mugs[i].id == steamId,
                                )
                              : SizedBox(height: mugSize),
                        ),
                    ],
                  ),
                ),
                // The bird's spot: the right end of the first step.
                if (row == 0)
                  const Positioned(
                    right: -ShelfRow.birdOut,
                    bottom: stepShadow + step - 6,
                    child: BookGag(
                      spot: HomeGags.shelfBird,
                      child: PencilCritter(
                        PencilCritterKind.bird,
                        size: ShelfRow.birdSize,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: HomeBookTokens.shelfGap,
            children: [
              for (var i = 0; i < columns; i++)
                Expanded(
                  child: i < mugs.length
                      ? ShelfName(mug: mugs[i])
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A flat shadow on the floor under the front lip of a step: a band of
/// [height] dp in ink at the shadow alpha. Never blurred.
class StepContactShadow extends StatelessWidget {
  const StepContactShadow({super.key});

  /// The band's height, in dp.
  static const double height = 4;

  @override
  Widget build(BuildContext context) {
    final style = context.pencil;
    return ExcludeSemantics(
      child: ColoredBox(
        color: PaperShadow.colorOf(style.colors.ink, dark: style.isDark),
      ),
    );
  }
}
