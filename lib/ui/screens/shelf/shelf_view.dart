import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../data/collection_store.dart';
import '../../../logic/shelf_whimsy.dart';
import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../catalog_scope.dart';
import '../../collection_scope.dart';
import '../../pencil/pencil.dart';
import '../../widgets/catalog_pending.dart';
import '../../widgets/ghost_mug.dart';
import '../../widgets/pet_critter.dart';
import 'home_gags.dart';
import 'shelf_add.dart';
import 'shelf_colophon.dart';
import 'shelf_dress.dart';
import 'shelf_empty.dart';
import 'shelf_mug.dart';
import 'shelf_order.dart';
import 'shelf_plant.dart';
import 'shelf_squirrel.dart';

/// The Shelf tab, as the slivers of its book page: the owned mugs standing
/// on steps, three to a step on a phone, in the order of the Sort setting,
/// the name of each printed under its step. With none it shows [ShelfEmpty].
///
/// The last spot after the last mug is the ghost mug ([GhostMug]): room for
/// one more, and the way to add it. A shelf filtered to a series has none.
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

  /// The mug the squirrel is greeting right now, or null. Kept while the
  /// visit runs, so the visit being written down does not take it away.
  String? _greet;

  /// Writes the visit down (once a day) and keeps the mug until it is over.
  void _greetStart(String mugId) {
    if (!mounted) return;
    setState(() => _greet = mugId);
    CollectionScope.storeOf(context)
        .updateSettings((s) => s.copyWith(squirrelVisit: ShelfSeason.now()));
  }

  void _greetDone() {
    if (mounted) setState(() => _greet = null);
  }

  /// Remembers the leaves the plant has shown.
  void _plantShown(int leaves) {
    if (!mounted) return;
    CollectionScope.storeOf(context)
        .updateSettings((s) => s.copyWith(plantLeaves: leaves));
  }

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
      entryOf: collection.entryOf,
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
              series:
                  [
                    for (final mug in catalog.mugs)
                      if (mug.series == series) mug.localSeries ?? series,
                  ].firstOrNull ??
                  series,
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
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.m)),
          SliverLayoutBuilder(
            builder: (context, constraints) => SliverMainAxisGroup(
              slivers: [
                _rowList(
                  mugs,
                  collection,
                  constraints.crossAxisExtent,
                  ghost: series == null,
                ),
                // Where the cat may lie or the bird perch: a short step of
                // its own under the last one, and the plant on another.
                SliverToBoxAdapter(
                  child: ShelfEnd(
                    leaves: plantLeavesFor(collection.ownedCount),
                    shown: collection.settings.plantLeaves,
                    onShown: _plantShown,
                    season: ShelfSeason.of(ShelfSeason.now()),
                  ),
                ),
                // The last page, only when the shelf is longer than a screen.
                if (_longerThanScreen(
                  mugs.length,
                  constraints.crossAxisExtent,
                  constraints.viewportMainAxisExtent,
                ))
                  const SliverToBoxAdapter(child: ShelfColophon()),
              ],
            ),
          ),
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

  /// The mug the squirrel comes to greet, or null: the newest one when it
  /// was added after the last visit ([squirrelDue]).
  String? _squirrelFor(String? newestId, CollectionState collection) {
    final added = newestId == null ? null : collection.entryOf(newestId)?.added;
    if (added == null) return null;
    return squirrelDue(
          added: added,
          lastVisit: collection.settings.squirrelVisit,
          today: ShelfSeason.now(),
        )
        ? newestId
        : null;
  }

  /// True when [count] mugs on a page [width] wide stand taller than the
  /// [viewport] (the room the list scrolls in). A rough measure: a step, its
  /// mugs and their names, each row.
  static bool _longerThanScreen(int count, double width, double viewport) {
    final columns = ShelfView.columnsFor(width);
    final rows = (count + columns - 1) ~/ columns;
    final row =
        ShelfView.mugSizeFor(width, columns) +
        PencilPopUp.stepHeight +
        2 * AppTextSizes.tag +
        ShelfView.rowGap;
    return rows * row > viewport;
  }

  Widget _rowList(
    List<Mug> mugs,
    CollectionState collection,
    double width, {
    required bool ghost,
  }) {
    final columns = ShelfView.columnsFor(width);
    final mugSize = ShelfView.mugSizeFor(width, columns);
    // The ghost mug takes one more spot, after the last mug.
    final slots = mugs.length + (ghost ? 1 : 0);
    final rows = (slots + columns - 1) ~/ columns;
    final steamId = _newest(mugs, collection);
    final greetId = _greet ?? _squirrelFor(steamId, collection);
    final season = ShelfSeason.of(ShelfSeason.now());
    Widget row(int index) {
      final from = index * columns;
      final to = math.min(from + columns, mugs.length);
      final here = from < to ? mugs.sublist(from, to) : const <Mug>[];
      final hasGhost = ghost && index == rows - 1;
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
        hasGhost,
        season,
        greetId != null && here.any((m) => m.id == greetId),
      );
      final cached = _rows[index];
      if (cached != null && cached.signature == signature) return cached.row;
      final built = ShelfRow(
        key: ValueKey('plank-${here.isEmpty ? 'ghost' : here.first.id}'),
        columns: columns,
        mugSize: mugSize,
        row: index,
        mugs: here,
        steamId: steamId,
        copies: copies,
        ghost: hasGhost,
        season: season,
        greetId: greetId,
        onGreetStart: _greetStart,
        onGreetDone: _greetDone,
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

/// The shelf's critter spots (owner decision D8): a short step of its own
/// at the left end of the shelf, under the last one, with the cat curled up
/// on it or the bird perched on it. Nothing takes room unless the page picked
/// the spot, and a critter never lies on bare paper, over a mug or over a
/// printed name. The step stands in a piece of its own (with the flat shadow
/// on the floor under its lip), the critter in another on top of it, so each
/// casts its own shadow.
class ShelfPerch extends StatelessWidget {
  const ShelfPerch({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Padding(
      padding: const EdgeInsets.only(left: AppSpacing.m),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Perch(
            spot: HomeGags.shelfCat,
            width: 150,
            critter: PetCritter(
              PencilCritterKind.catSleeping,
              label: Strings.petCatLabel,
            ),
          ),
          _Perch(
            spot: HomeGags.shelfDog,
            width: 150,
            critter: PetCritter(
              PencilCritterKind.dogSleeping,
              label: Strings.petDogLabel,
            ),
          ),
          _Perch(
            spot: HomeGags.shelfHedgehog,
            width: 120,
            critter: PetCritter(
              PencilCritterKind.hedgehog,
              label: Strings.petHedgehogLabel,
            ),
          ),
          _Perch(
            spot: HomeGags.shelfBird,
            width: 100,
            critter: PetCritter(
              PencilCritterKind.bird,
              label: Strings.petBirdLabel,
              size: ShelfPerch.birdSize,
              flyby: true,
            ),
          ),
        ],
      ),
    ),
  );

  /// The bird is the plan's size (48) times 1.3.
  static const Size birdSize = Size(62, 62);
}

class _Perch extends StatelessWidget {
  const _Perch({
    required this.spot,
    required this.width,
    required this.critter,
  });

  final BookGagSpot spot;
  final double width;
  final PetCritter critter;

  @override
  Widget build(BuildContext context) {
    const shadow = StepContactShadow.height;
    final box = critter.boxSize;
    // Room over the step for the critter and the "z z" of a sleeping cat.
    final height =
        shadow + HomeBookTokens.stepFoot + 4 + box.height + AppSpacing.s;
    return BookGag(
      spot: spot,
      interactive: true,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: PencilPopUp.stepHeight + shadow,
              child: const StandUp(
                depth: BookDepth.floor,
                child: _StepWithShadow(),
              ),
            ),
            Positioned(
              bottom: shadow + HomeBookTokens.stepFoot + 4,
              left: 0,
              right: 0,
              child: Center(
                child: StandUp(depth: BookDepth.floor, child: critter),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A step with its flat floor shadow under the lip, filling its box.
class _StepWithShadow extends StatelessWidget {
  const _StepWithShadow();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Expanded(child: PencilPlank(step: true, seed: 7)),
      SizedBox(height: StepContactShadow.height, child: StepContactShadow()),
    ],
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
    this.ghost = false,
    this.season,
    this.greetId,
    this.onGreetStart,
    this.onGreetDone,
  });

  /// How much higher than the token the mugs' feet stand: the slot line
  /// sits in the middle of the step's top face, not on its crease.
  static const double footLift = 6;

  final int columns;
  final double mugSize;

  /// The row's place from the top of the shelf: its stand-up order.
  final int row;
  final List<Mug> mugs;
  final List<int> copies;

  /// The mug that gets the steam doodle, or null.
  final String? steamId;

  /// True when the ghost mug takes the spot after the last mug of this row.
  final bool ghost;

  /// The dressing of the season on the step, or null (summer).
  final ShelfSeason? season;

  /// The mug the squirrel greets, if it is one of this row's.
  final String? greetId;
  final ValueChanged<String>? onGreetStart;
  final VoidCallback? onGreetDone;

  @override
  Widget build(BuildContext context) {
    const step = PencilPopUp.stepHeight;
    const stepShadow = StepContactShadow.height;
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
                // The season lies on the step, under the mugs' feet.
                if (season != null)
                  ShelfDress.onStep(
                    season: season!,
                    left: 6 - AppSpacing.m,
                    right: 6 - AppSpacing.m,
                    stepBottom: stepShadow,
                    seed: 57 + row % 3,
                  ),
                Padding(
                  padding: const EdgeInsets.only(
                    bottom:
                        HomeBookTokens.stepFoot +
                        stepShadow +
                        ShelfRow.footLift,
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
                              : ghost && i == mugs.length
                              ? GhostMug(
                                  size: mugSize,
                                  onTap: () => openAddChoice(context),
                                )
                              : SizedBox(height: mugSize),
                        ),
                    ],
                  ),
                ),
                // The squirrel stands in front, by the mug it greets.
                if (greetId != null && mugs.any((m) => m.id == greetId))
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom:
                        HomeBookTokens.stepFoot +
                        stepShadow +
                        ShelfRow.footLift,
                    height: mugSize,
                    child: Row(
                      spacing: HomeBookTokens.shelfGap,
                      children: [
                        for (var i = 0; i < columns; i++)
                          Expanded(
                            child: i < mugs.length && mugs[i].id == greetId
                                ? Align(
                                    alignment: Alignment.bottomLeft,
                                    child: ShelfSquirrel(
                                      key: const ValueKey('squirrel'),
                                      onStart: () =>
                                          onGreetStart?.call(greetId!),
                                      onDone: () => onGreetDone?.call(),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                      ],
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
                      : ghost && i == mugs.length
                      ? GhostName(onTap: () => openAddChoice(context))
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
        color: PaperShadow.colorOf(style.colors.inkFixed, dark: style.isDark),
      ),
    );
  }
}
