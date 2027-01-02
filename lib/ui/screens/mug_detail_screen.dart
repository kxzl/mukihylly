import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/scene_art_source.dart';
import '../../l10n/l10n.dart';
import '../../logic/parse_amount.dart';
import '../../models/app_settings.dart';
import '../../models/collection_entry.dart';
import '../../models/eur_rates.dart';
import '../../models/mug.dart';
import '../../models/owned_since.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_images_scope.dart';
import '../catalog_scope.dart';
import '../capture_scope.dart';
import '../catalog_images_scope.dart';
import '../collection_scope.dart';
import '../book/book.dart';
import '../motion/motion.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../pencil/pencil_painters.dart' show FieldPainter;
import '../routes.dart';
import '../scene/scene_backdrop.dart';
import '../scene_scope.dart';
import '../ui_scale.dart';
import '../widgets/copies_tower.dart';
import '../widgets/add_mug.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/mug_picture.dart';
import '../widgets/toggle_mark.dart';
import '../widgets/yes_tick.dart';
import 'my_photo_screen.dart';
import 'owned_since_sheet.dart';
import 'overview/overview_stats.dart';
import 'overview/printed.dart';

/// The detail screen of one mug, found in the catalog by [mugId]: the pop-up
/// spread of the book (owner decision D1, crease at half the page). On the
/// stage over the crease the big mug stands between two framing trees, with a
/// curl of steam; everything else is printed on the floor: a sentence that
/// says whether the mug is yours, the buttons as verbs, then "How many",
/// worth, note and the facts between pencil rules. An owned mug has no big
/// button: "Remove from my shelf" is a plain line at the bottom. After a
/// removal, Undo stays in the page, with no clock, until the page is left.
/// The dog-ear corner is Back.
///
/// The big mug is the [MugHero] the shelf card flies into
/// (`MugFlightRoute`): it does not stand up with the page, so the flight
/// lands on its resting rectangle. At large text sizes the wall is only the
/// header band, and the mug takes the top of the floor instead.
class MugDetailScreen extends StatefulWidget {
  const MugDetailScreen({super.key, required this.mugId});

  final String mugId;

  /// Where a bird may land on the mug's handle.
  static const BookGagSpot handleSpot = BookGagSpot('handle');

  @override
  State<MugDetailScreen> createState() => _MugDetailScreenState();
}

/// What a removal on this page took away, with the hold that keeps its photo.
/// [swaps] is [CollectionStore.swapCount] then: once another collection has
/// taken its place, the entry is not for it.
typedef _Undo = ({CollectionEntry entry, VoidCallback release, int swaps});

class _MugDetailScreenState extends State<MugDetailScreen> {
  /// The removal that can still be taken back, or null. It lives as long as
  /// the page: no timer.
  _Undo? _undo;

  String get mugId => widget.mugId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeOverNote());
  }

  /// No note from the page before lies over this page's buttons. When it was
  /// the "removed" note of this mug, its Undo moves into the page.
  void _takeOverNote() {
    if (!mounted) return;
    final store = CollectionScope.storeOf(context);
    final entry = removedByNote(store, mugId);
    if (entry != null) {
      // Before the note lets go, so the photo is never without a holder.
      final release = store.undoHolds.hold(mugId);
      setState(
        () => _undo = (
          entry: entry,
          release: release,
          swaps: store.swapCount,
        ),
      );
    }
    StickyNoteToast.dismissAction(context);
  }

  @override
  void didUpdateWidget(MugDetailScreen old) {
    super.didUpdateWidget(old);
    if (old.mugId != widget.mugId) _forget();
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  void _forget() {
    _undo?.release();
    _undo = null;
  }

  /// Takes the mug off the shelf or the wishlist.
  Future<void> _remove() async {
    final store = CollectionScope.storeOf(context);
    if (refuseIfReadOnly(context, store)) return;
    final entry = store.value.entryOf(mugId);
    if (entry == null) return;
    if (removalLoses(entry) && !await confirmRemoval(context, entry)) return;
    final old = store.value.entryOf(mugId);
    if (!mounted || old == null) return;
    _forget();
    // Before the removal, so the photo is never without a holder.
    final release = store.undoHolds.hold(mugId);
    setState(
      () =>
          _undo = (entry: old, release: release, swaps: store.swapCount),
    );
    store.unmark(mugId);
  }

  void _restore() {
    final undo = _undo;
    if (undo == null) return;
    final store = CollectionScope.storeOf(context);
    if (undo.swaps == store.swapCount) store.restore(mugId, undo.entry);
    setState(_forget);
  }

  /// "I have this mug" and "Put on my wishlist". After a removal on this page
  /// the removed entry comes back first, so nothing of it is lost.
  void _mark(Mark mark) {
    _restore();
    // The page says the state itself: no note over its buttons.
    if (CollectionScope.storeOf(context).value.markOf(mugId) != mark) {
      toggleMark(context, mugId, mark, note: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    // The sign carries the mug's name once the mug is found; the generic
    // "Mug" stays for the loading, error and not-found pages.
    String title = Strings.detailTitle;
    Mug? mug;
    Widget? message;
    if (catalog == null) {
      message = CatalogPending(state: state);
    } else {
      mug = catalog.mugs.where((m) => m.id == mugId).firstOrNull;
      if (mug == null) {
        message = Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.m,
              children: [
                Text(Strings.mugNotFound, textAlign: TextAlign.center),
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
      } else {
        title = mug.localName;
      }
    }
    final header = BookHeader(
      title: title,
      joints: mug?.nameJoints ?? const [],
      back: true,
    );
    if (mug == null) {
      return BookPage(
        pageKey: 'mug:$mugId',
        crease: BookCrease.low,
        header: header,
        slivers: [SliverFillRemaining(hasScrollBody: false, child: message)],
      );
    }
    final large = UiScale.textFactorOf(context) >= BookTokens.largeTextScale;
    return BookPage(
      pageKey: 'mug:$mugId',
      crease: BookCrease.spread,
      header: header,
      gagSpots: const [MugDetailScreen.handleSpot],
      wallProps: [if (!large) _MugStage(mug: mug)],
      slivers: [
        SliverPadding(
          padding: printedSides(top: AppSpacing.m),
          sliver: SliverToBoxAdapter(
            child: _MugFloor(
              mug: mug,
              mugOnFloor: large,
              removed: _undo?.entry,
              removedSwaps: _undo?.swaps,
              onHave: () => _mark(Mark.owned),
              onWish: () => _mark(Mark.wishlist),
              onRemove: _remove,
              onUndo: _restore,
            ),
          ),
        ),
      ],
    );
  }
}

/// The tree that goes with the scene [context] shows: birch for the pencil
/// scenes, spruce for the ink ones (birch when there is no scene, as in a
/// widget test).
PencilTreeKind _treeKind(BuildContext context) {
  if (!SceneBackdrop.canShow(context)) return PencilTreeKind.birch;
  final settings = CollectionScope.of(context).settings;
  final style = SceneScope.of(context).current(settings).style;
  return style == SceneStyleSet.ink
      ? PencilTreeKind.spruce
      : PencilTreeKind.birch;
}

/// The big mug as the Hero the shelf card lands on: the user's own photo,
/// else the catalog picture, else the same cut-paper mug the shelf draws, so
/// the flight lands on the picture it lifted.
class _BigMug extends StatelessWidget {
  const _BigMug({required this.mug, required this.size});

  final Mug mug;
  final double size;

  @override
  Widget build(BuildContext context) {
    final entry = CollectionScope.of(context).entryOf(mug.id);
    // The die-cut mug (owner decision D7) stands on the foot of its box. It
    // is not in a StandUp: the Hero lands on its resting rectangle.
    final mugHero = MarkHop(
      active: entry?.mark == Mark.owned,
      child: MugHero(
        mugId: mug.id,
        spot: MugHeroSpot.page,
        // In colour also when not owned: the flight from Not yet owned lands
        // as it took off, and the state line below says in words what is yours.
        child: MugPicture(mug: mug, size: size, dieCut: true, colour: true),
      ),
    );
    // It flies only as this page comes and goes. The page of its series, which
    // slides over this one, shows the same mug: no flight to or from there.
    final over = ModalRoute.of(context)?.secondaryAnimation;
    if (over == null) return mugHero;
    return AnimatedBuilder(
      animation: over,
      child: mugHero,
      builder: (context, child) =>
          HeroMode(enabled: over.isDismissed, child: child!),
    );
  }
}

/// How far a frame tree runs off the edge of its page, in dp.
const double _treeBleed = 10;

/// The two trees that frame the spread, [height] high. An open scene
/// ([SceneArt.open]) is drawn to the page edges and frames itself: it gets
/// none. A scene without art, or whose art still loads, keeps them.
class _FrameTrees extends StatelessWidget {
  const _FrameTrees({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final trees = _trees(_treeKind(context));
    if (!SceneBackdrop.canShow(context)) return trees;
    final settings = CollectionScope.of(context).settings;
    final id = SceneScope.of(context).current(settings).id;
    final bundle = DefaultAssetBundle.of(context);
    return FutureBuilder(
      future: loadSceneArt(bundle),
      initialData: loadedSceneArt(bundle),
      builder: (context, snapshot) =>
          sceneArtOf(snapshot.data, id)?.day.open ?? false
          ? const SizedBox.shrink()
          : trees,
    );
  }

  Widget _trees(PencilTreeKind kind) {
    final tree = StandUp(
      depth: BookDepth.mid,
      child: PencilFrameTree(kind: kind, height: height),
    );
    // Each tree runs a little off the edge of its page, so the pair frames
    // the spread as in a pop-up book.
    return Stack(
      children: [
        Positioned(left: -_treeBleed, bottom: 0, child: tree),
        Positioned(right: -_treeBleed, bottom: 0, child: tree),
      ],
    );
  }
}

/// The stage over the crease: two framing trees (not for an open scene), the
/// big mug on the crease and a curl of steam over it. A wall prop of the page: it fills the room
/// from the top of the page to the crease and everything stands on its bottom
/// edge.
class _MugStage extends StatelessWidget {
  const _MugStage({required this.mug});

  final Mug mug;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final band = top + BookTokens.headerGuess + BookTokens.headerBandGap;
    final page = BookPage.watchHeader(context);
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxHeight - band;
        // The mug and its steam come first; a short stage makes the mug
        // smaller rather than letting it run into the sign.
        var size = math.min(
          DetailBookTokens.mugSize,
          math.max(0.0, room - DetailBookTokens.steamRoom),
        );
        // A sign taller than guessed (a long name, large text, a narrow
        // phone) would hang over the mug: the mug then ends under the sign as
        // it was measured. A mug already clear of it keeps its size.
        final underSign = math.max(
          DetailBookTokens.mugMinSize,
          box.maxHeight - page.bandBottom,
        );
        size = math.min(size, underSign);
        final tree = math.min(
          DetailBookTokens.treeMaxHeight,
          math.max(0.0, box.maxHeight - band),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            _FrameTrees(height: tree),
            if (size > 0)
              _RisingMug(
                size: size,
                child: SizedBox.square(
                  dimension: size,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: _BigMug(mug: mug, size: size),
                      ),
                      if (!context.pencil.clear)
                        Positioned(
                          left: size * 0.5 - PencilTokens.steamSize.width / 2,
                          bottom: size,
                          child: const StandUp(
                            depth: BookDepth.floor,
                            child: IgnorePointer(child: PencilDoodle.steam()),
                          ),
                        ),
                      // A short stage (a phone on its side) makes the mug
                      // small, and the bird would sit on top of it.
                      if (size >= DetailBookTokens.mugSize * 0.75)
                        Positioned(
                          right: -size * 0.1,
                          top: size * 0.22,
                          child: const BookGag(
                            spot: MugDetailScreen.handleSpot,
                            child: StandUp(
                              depth: BookDepth.floor,
                              child: PencilCritter(PencilCritterKind.bird),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The big mug at the foot of the stage. The stage moves up as the page
/// scrolls ([BookTokens.parallaxMid]); the mug is held back from that to a
/// gentle rise of its own ([BookTokens.parallaxMug]). A rise past the room
/// over the mug is taken from its height, so it never goes up into the title
/// sign. Only transforms change on a scroll.
class _RisingMug extends StatelessWidget {
  const _RisingMug({required this.size, required this.child});

  /// The side of the mug's box.
  final double size;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Reduced motion: the stage does not move either.
    if (AppMotion.of(context).reduced) {
      return Align(alignment: Alignment.bottomCenter, child: child);
    }
    final page = BookPage.of(context);
    return LayoutBuilder(
      builder: (context, box) => ValueListenableBuilder<double>(
        valueListenable: page.scroll,
        child: child,
        builder: (context, offset, child) {
          final rise = offset * BookTokens.parallaxMug;
          // The room over the steam at rest, up to the header band as it was
          // measured.
          final free = math.max(
            0.0,
            box.maxHeight - size - DetailBookTokens.steamRoom - page.bandBottom,
          );
          final scale = (1 - math.max(0.0, rise - free) / size).clamp(0.5, 1.0);
          // Always the same widgets, so the Hero under them is never rebuilt
          // from scratch when the scroll leaves or comes back to the top.
          return Transform.translate(
            offset: Offset(0, offset * BookTokens.parallaxMid - rise),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Transform.scale(
                scale: scale,
                alignment: Alignment.bottomCenter,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Everything under the crease, printed on the floor sheet.
class _MugFloor extends StatelessWidget {
  const _MugFloor({
    required this.mug,
    required this.mugOnFloor,
    required this.removed,
    required this.removedSwaps,
    required this.onHave,
    required this.onWish,
    required this.onRemove,
    required this.onUndo,
  });

  final Mug mug;

  /// Large text: the stage has no room, so the mug sits on the floor.
  final bool mugOnFloor;

  /// The entry a removal on this page took away, while Undo is on offer.
  final CollectionEntry? removed;
  final int? removedSwaps;
  final VoidCallback onHave;
  final VoidCallback onWish;
  final VoidCallback onRemove;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final collection = CollectionScope.of(context);
    final entry = collection.entryOf(mug.id);
    final owned = entry?.mark == Mark.owned;
    final wished = entry?.mark == Mark.wishlist;
    final swapped = removedSwaps != CollectionScope.storeOf(context).swapCount;
    final removed = entry == null && !swapped ? this.removed : null;
    final currency = collection.settings.currency;
    final year = mug.year;
    final series = mug.localSeries;
    final rates = CatalogScope.ratesOf(context);
    final guide = mugGuideText(mug, currency, rates);
    final mid = guideMiddleEur(mug.valueHint, rates);
    final rows = <Widget>[
      if (entry != null && owned) ...[
        _HowMany(
          key: ValueKey('copies-${mug.id}'),
          mugId: mug.id,
          extra: entry.duplicates,
        ),
        _ValueField(
          key: ValueKey('value-${mug.id}'),
          mugId: mug.id,
          stored: entry.value,
          storedCurrency: entry.currency,
          displayCurrency: currency,
          guideEur: mid,
          rates: rates,
        ),
      ],
      if (entry != null)
        _NoteField(
          key: ValueKey('note-${mug.id}'),
          mugId: mug.id,
          stored: entry.note,
        ),
      if (year != null) _Fact(Strings.detailYear, '$year'),
      if (mug.sizeL case final size?)
        _Fact(Strings.detailSize, Strings.mugSize(size)),
      if (series != null)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.s,
          children: [
            _Fact(Strings.detailSeries, series),
            if (mug.series case final name?)
              PencilButton(
                key: const ValueKey('whole-series'),
                label: Strings.seeWholeSeries,
                primary: false,
                index: 2,
                maxLines: 3,
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.series(name)),
              ),
          ],
        ),
      if (guide != null) _Fact(Strings.detailGuide, guide),
      if (entry != null && owned)
        _OwnedSinceRow(
          key: ValueKey('owned-since-${mug.id}'),
          mugId: mug.id,
          entry: entry,
        ),
      if (entry != null && wished)
        _Fact(Strings.detailAdded, Strings.date(entry.added)),
    ];
    // Only what is out of the ordinary: a special edition, a retired mug.
    final kind = mug.edition != MugEdition.regular || mug.retired != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mugOnFloor)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.m),
            child: Center(
              child: _BigMug(mug: mug, size: DetailBookTokens.mugSize),
            ),
          ),
        // Right under the picture.
        if (!_stack(context)) _PhotoCredit(mug: mug),
        if (removed != null) ...[
          _UndoCard(mark: removed.mark, onUndo: onUndo),
          const SizedBox(height: AppSpacing.m),
        ],
        _StateLine(owned: owned, wished: wished),
        // Right under "You have this mug", on the first screen.
        if (entry != null && owned && CaptureScope.of(context) != null) ...[
          const SizedBox(height: AppSpacing.s),
          _PhotoButtons(
            key: ValueKey('photo-buttons-${mug.id}'),
            mugId: mug.id,
            hasPhoto: entry.photo != null,
          ),
        ],
        if (!owned) ...[
          const SizedBox(height: AppSpacing.s),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: DetailBookTokens.mainButton,
            ),
            child: PencilButton(
              key: const ValueKey('mark-owned'),
              label: Strings.iHaveMug,
              glyph: _stack(context) ? null : PencilGlyph.plus,
              maxLines: 3,
              onPressed: onHave,
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          // The stars play once when a tap fills the heart (decision N).
          PencilStarBurst(
            filled: wished,
            child: PencilButton(
              key: const ValueKey('mark-wishlist'),
              index: 1,
              primary: false,
              label: wished ? Strings.wishTake : Strings.wishPut,
              glyph: _stack(context)
                  ? null
                  : wished
                  ? PencilGlyph.wishlistFilled
                  : PencilGlyph.wishlistOutline,
              maxLines: 3,
              onPressed: wished ? onRemove : onWish,
            ),
          ),
        ],
        // At larger text the line is tall: under the main buttons, so it pushes
        // none of them off a small phone.
        if (_stack(context)) _PhotoCredit(mug: mug),
        if (kind) ...[
          const SizedBox(height: AppSpacing.m),
          _KindLine(mug: mug),
        ],
        if (mug.localDescription case final description?) ...[
          const SizedBox(height: AppSpacing.s),
          Text(description, style: text.bodyMedium),
        ],
        if (rows.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.m),
          const PrintedRule(),
          for (final row in rows) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm - DetailBookTokens.rowAir,
              ),
              child: row,
            ),
            const PrintedRule(),
          ],
        ],
        if (entry?.photo != null && owned && CaptureScope.of(context) != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.m),
            child: _RemovePhoto(mug: mug),
          ),
        if (guide != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.m),
            child: Text(Strings.guideNote, style: text.bodySmall),
          ),
        if (owned)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.l),
            child: PencilButton(
              key: const ValueKey('remove-from-shelf'),
              label: Strings.menuRemoveOwned,
              primary: false,
              index: 5,
              maxLines: 3,
              onPressed: onRemove,
            ),
          ),
      ],
    );
  }
}

/// Who took the picture above, only while it is the catalog picture of a
/// collector's photo: never under the user's own photo or a drawn mug. One
/// plain text, so a long name wraps and a screen reader reads it once.
class _PhotoCredit extends StatelessWidget {
  const _PhotoCredit({required this.mug});

  final Mug mug;

  @override
  Widget build(BuildContext context) {
    // The name the drawn picture carries, not just what the catalog says.
    final name = CatalogImagesScope.maybeOf(context)?.creditOf(mug);
    if (name == null) return const SizedBox.shrink();
    // The same choice as [MugPicture]: an owned mug's photo comes first.
    final entry = CollectionScope.of(context).entryOf(mug.id);
    final own =
        entry?.mark == Mark.owned &&
        entry?.photo != null &&
        CaptureScope.of(context) != null;
    if (own) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Text(
        name.isEmpty
            ? Strings.photoCreditNobody
            : Strings.photoCreditName(name),
        key: const ValueKey('photo-credit'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

/// Whether the mug is yours, as a sentence; a tick for yes, so colour does not
/// carry it. A live region: a screen reader hears the answer to its tap.
class _StateLine extends StatelessWidget {
  const _StateLine({required this.owned, required this.wished});

  final bool owned;
  final bool wished;

  @override
  Widget build(BuildContext context) {
    // The saved mugs could not be read: nothing is said about having it. The
    // buttons say why on a tap.
    if (CollectionScope.storeOf(context).marksUnknown) {
      return const SizedBox.shrink();
    }
    return Semantics(
      liveRegion: true,
      container: true,
      child: Column(
        key: const ValueKey('mug-state'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          Row(
            spacing: AppSpacing.s,
            children: [
              if (owned)
                const YesTick(
                  key: ValueKey('mug-tick'),
                  size: DetailBookTokens.tick,
                ),
              Expanded(
                child: Text(
                  owned ? Strings.haveMug : Strings.notHaveMug,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
          if (wished)
            Text(
              Strings.onWishlist,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
        ],
      ),
    );
  }
}

/// "Removed from your shelf" with Undo, printed in the page. It comes into
/// view by itself and stays until the page is left.
class _UndoCard extends StatefulWidget {
  const _UndoCard({required this.mark, required this.onUndo});

  /// The mark that was removed.
  final Mark mark;
  final VoidCallback onUndo;

  @override
  State<_UndoCard> createState() => _UndoCardState();
}

class _UndoCardState extends State<_UndoCard> {
  @override
  void initState() {
    super.initState();
    // The removal was at the foot of a longer page: back to the top, and then
    // only as far down as it takes to see all of this card (large text).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.maybeOf(context)?.position.jumpTo(0);
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final removed = widget.mark == Mark.owned
        ? Strings.removedHere
        : Strings.removedWishHere;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: PencilCard(
        key: const ValueKey('removed-card'),
        tint: PencilTint.lavender,
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.s,
          children: [
            // The live region is on the text, so it is announced, with
            // the Undo it offers.
            Semantics(
              liveRegion: true,
              label: Strings.removedSpoken(removed),
              child: ExcludeSemantics(
                child: Text(removed, style: text.titleMedium),
              ),
            ),
            PencilButton(
              key: const ValueKey('page-undo'),
              index: 2,
              primary: false,
              label: Strings.undo,
              onPressed: widget.onUndo,
            ),
            ExcludeSemantics(
              child: Text(Strings.undoUntilLeave, style: text.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }
}

/// What is out of the ordinary about a mug: a special edition and the year it
/// was retired. A retired mug has a lamp dot before the year, and the text in
/// bold, so the state is not carried by colour alone.
class _KindLine extends StatelessWidget {
  const _KindLine({required this.mug});

  final Mug mug;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final style = printedTitle(context);
    final retired = mug.retired;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.m,
      runSpacing: AppSpacing.xs,
      children: [
        if (mug.edition != MugEdition.regular)
          Text(Strings.edition(mug.edition), style: style),
        if (retired != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.xs + 2,
            children: [
              ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.lamp,
                    border: Border.all(color: c.pencil),
                  ),
                  child: const SizedBox.square(
                    dimension: DetailBookTokens.retiredDot,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  Strings.retiredIn(retired),
                  style: style.copyWith(fontWeight: AppFontWeights.title),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// True when the text is large enough that a row of two buttons or a label
/// beside a field no longer fits: the pieces stack instead.
bool _stack(BuildContext context) =>
    UiScale.textFactorOf(context) > BookTokens.stackTextScale;

/// One row of the facts card: a label (with an optional hint under it) on the
/// left and its value or control on the right. A large text size stacks the
/// two, so nothing is squeezed. Every row of the card is built from this, so
/// the labels and values line up the same way.
class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.label,
    this.hint,
    this.extra,
    required this.trailing,
    this.spoken = true,
  });

  final String label;
  final String? hint;

  /// A line under the hint, such as a value's conversion.
  final String? extra;
  final Widget trailing;

  /// False when [trailing] says the label itself (a text field), so a screen
  /// reader does not read it twice.
  final bool spoken;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hint = this.hint;
    final extra = this.extra;
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.labelLarge),
        if (hint != null) Text(hint, style: text.bodySmall),
      ],
    );
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        spoken ? names : ExcludeSemantics(child: names),
        if (extra != null)
          Text(
            extra,
            key: const ValueKey('value-converted'),
            style: text.bodyMedium,
          ),
      ],
    );
    if (_stack(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [labels, trailing],
      );
    }
    return Row(
      spacing: AppSpacing.s,
      children: [
        Expanded(child: labels),
        trailing,
      ],
    );
  }
}

/// A read-only fact: the label and its value, the value in the body style.
class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _FactRow(
      label: label,
      trailing: _stack(context)
          ? Text(value, style: text.bodyLarge)
          : Flexible(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  value,
                  style: text.bodyLarge,
                  textAlign: TextAlign.end,
                ),
              ),
            ),
    );
  }
}

/// When the user got an owned mug: the label "Owned" and the date, the year
/// ("Since 2015") or "Date not known", and a Change button under it. A tap on
/// the row opens the sheet too. The day added in the app is never touched.
class _OwnedSinceRow extends StatelessWidget {
  const _OwnedSinceRow({super.key, required this.mugId, required this.entry});

  final String mugId;
  final CollectionEntry entry;

  /// The text of [since]: an app date and an exact date print as a day.
  static String text(OwnedSince since, DateTime added) => switch (since.kind) {
    OwnedSinceKind.app => Strings.date(added),
    OwnedSinceKind.exact => Strings.date(since.date!),
    OwnedSinceKind.year => Strings.ownedSinceYear(since.year!),
    OwnedSinceKind.unknown => Strings.ownedDateUnknown,
  };

  Future<void> _edit(BuildContext context) async {
    final store = CollectionScope.storeOf(context);
    if (refuseIfReadOnly(context, store)) return;
    final now = DateTime.now();
    final chosen = await showOwnedSinceSheet(
      context,
      current: entry.since,
      added: entry.added,
      today: DateTime(now.year, now.month, now.day),
    );
    if (chosen != null) store.setOwnedSince(mugId, chosen);
  }

  @override
  Widget build(BuildContext context) {
    final value = text(entry.since, entry.added);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s,
      children: [
        GestureDetector(
          key: const ValueKey('owned-since-row'),
          behavior: HitTestBehavior.opaque,
          // The Change button below is the way for a screen reader.
          excludeFromSemantics: true,
          onTap: () => _edit(context),
          child: _Fact(Strings.ownedWhen, value),
        ),
        PencilButton(
          key: const ValueKey('owned-since-edit'),
          index: 4,
          primary: false,
          onPressed: () => _edit(context),
          label: Strings.ownedChange,
        ),
      ],
    );
  }
}

/// "Add my photo", or, when there is one, "Retake my photo" with "Share my
/// photo" beside it (under it with large text). Only for owned mugs.
class _PhotoButtons extends StatefulWidget {
  const _PhotoButtons({super.key, required this.mugId, required this.hasPhoto});

  final String mugId;
  final bool hasPhoto;

  @override
  State<_PhotoButtons> createState() => _PhotoButtonsState();
}

class _PhotoButtonsState extends State<_PhotoButtons> {
  /// A second tap while the sheet is on its way does nothing.
  bool _sharing = false;
  bool _failed = false;

  @override
  void didUpdateWidget(_PhotoButtons old) {
    super.didUpdateWidget(old);
    // The failure was about the photo that has gone, or the one before.
    if (old.hasPhoto != widget.hasPhoto) _failed = false;
  }

  void _take() {
    final store = CollectionScope.storeOf(context);
    if (refuseIfReadOnly(context, store)) return;
    if (_failed) setState(() => _failed = false);
    MyPhotoScreen.open(context, widget.mugId);
  }

  /// Shares the user's own photo, never a catalog picture: only the file the
  /// entry points at is read. It changes nothing, so it also works in a
  /// session that saves nothing.
  Future<void> _share(BuildContext button) async {
    if (_sharing) return;
    _sharing = true;
    if (_failed) setState(() => _failed = false);
    final services = CaptureScope.of(context)!;
    final store = CollectionScope.storeOf(context);
    final box = button.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    final mugId = widget.mugId;
    final route = ModalRoute.of(context);
    final taken = store.value.entryOf(mugId)?.photoAt;
    // Whether the sheet is still asked for: the user has not left the page,
    // gone to another one, or retaken or removed the photo meanwhile.
    bool wanted() {
      if (!mounted || !(route?.isCurrent ?? true)) return false;
      final entry = store.value.entryOf(mugId);
      return entry?.mark == Mark.owned &&
          entry?.photo != null &&
          entry?.photoAt == taken;
    }

    try {
      // Read under the mug's lock, so no retake or conversion moves the file.
      final (bytes, cutout) = await services.photos.locked(mugId, () async {
        final entry = store.value.entryOf(mugId)!;
        return (
          await services.photos.file(entry.photo!).readAsBytes(),
          entry.photoCutout,
        );
      });
      if (!wanted()) return;
      await services.sharePicture(
        bytes,
        cutout: cutout,
        origin: origin,
        wanted: wanted,
      );
    } catch (_) {
      if (wanted()) setState(() => _failed = true);
    } finally {
      _sharing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final beside = widget.hasPhoto && !_stack(context);
    final take = PencilButton(
      key: const ValueKey('photo-add'),
      index: 2,
      primary: false,
      tight: beside,
      onPressed: _take,
      label: widget.hasPhoto ? Strings.photoReplace : Strings.photoAdd,
    );
    if (!widget.hasPhoto) return take;
    final share = Builder(
      builder: (button) => PencilButton(
        key: const ValueKey('photo-share'),
        index: 3,
        primary: false,
        tight: beside,
        maxLines: 3,
        onPressed: () => _share(button),
        label: Strings.photoShare,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s,
      children: [
        if (beside)
          Row(
            spacing: AppSpacing.s,
            children: [
              Expanded(child: take),
              Expanded(child: share),
            ],
          )
        else ...[
          take,
          share,
        ],
        if (_failed)
          Semantics(
            liveRegion: true,
            container: true,
            child: Text(
              Strings.photoShareFailed,
              key: const ValueKey('share-failed'),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
      ],
    );
  }
}

/// "Remove my photo", low on the page, with a confirm.
class _RemovePhoto extends StatelessWidget {
  const _RemovePhoto({required this.mug});

  final Mug mug;

  Future<void> _remove(BuildContext context) async {
    final mugId = mug.id;
    final store = CollectionScope.storeOf(context);
    if (refuseIfReadOnly(context, store)) return;
    final photos = CaptureScope.of(context)?.photos;
    final confirmed = await showPencilConfirm(
      context,
      title: Strings.photoRemoveTitle,
      // Only a picture that is on the phone can come back.
      message: mugSourceOf(context, mug).image != null
          ? Strings.photoRemoveBody
          : Strings.photoRemoveBodyAlone,
      confirmLabel: Strings.photoRemoveConfirm,
      cancelLabel: Strings.photoCancel,
      loses: true,
    );
    if (!confirmed) return;
    final swaps = store.swapCount;
    store.clearPhoto(mugId);
    // The file goes only once the saved collection no longer points at it: a
    // kill in between must not leave a link to a deleted file.
    Future<void> delete() async => photos?.delete(
      mugId,
      // An Undo on offer may bring back an entry that has a photo.
      // After a swap the file is the new collection's.
      safe: () =>
          store.swapCount == swaps &&
          !store.readOnly &&
          !store.undoHolds.holds(mugId) &&
          store.value.entryOf(mugId)?.photo == null,
    );
    final settled = await store.flushChecked();
    // A failed save or an Undo on offer keeps the file for now, also when this
    // page is gone by then: nothing else would ever delete it.
    void later() {
      if (store.saveFailed.value || store.undoHolds.holds(mugId)) return;
      store.saveFailed.removeListener(later);
      store.undoHolds.removeListener(later);
      delete();
    }

    store.saveFailed.addListener(later);
    store.undoHolds.addListener(later);
    if (settled) later();
  }

  @override
  Widget build(BuildContext context) => PencilButton(
    key: const ValueKey('photo-remove'),
    index: 3,
    primary: false,
    onPressed: () => _remove(context),
    label: Strings.photoRemove,
  );
}

/// A text field on the white paper slip of the pop-up book (`FieldPainter`
/// with `slip: true`, two slot lines). `PencilTextField(slip: true)` is one
/// line with no keyboard type, so the value and the note are built here from
/// the same painter: a real [TextField] with no border of its own, the hint
/// as plain text behind it while it is empty (Material's hint fades through
/// an opacity layer). [fieldKey] goes on the [TextField].
class _SlipField extends StatefulWidget {
  const _SlipField({
    required this.fieldKey,
    required this.controller,
    required this.onChanged,
    required this.label,
    this.help,
    this.hint,
    this.suffix,
    this.keyboardType,
    this.inputFormatters,
    this.textAlign = TextAlign.start,
    this.textCapitalization = TextCapitalization.none,
    this.minLines,
    this.maxLines = 1,
    this.index = 0,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// What a screen reader says for the field (the row label printed beside
  /// it is a separate text, so the field cannot borrow it).
  final String label;

  /// A second sentence for a screen reader, after [label].
  final String? help;
  final String? hint;

  /// The currency code after the number.
  final String? suffix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextAlign textAlign;
  final TextCapitalization textCapitalization;
  final int? minLines;
  final int? maxLines;
  final int index;

  @override
  State<_SlipField> createState() => _SlipFieldState();
}

class _SlipFieldState extends State<_SlipField> {
  /// Room above and below the text inside the field (a 48 dp box for one
  /// line of field text).
  static const double _pad = 12;

  /// Room kept under the typing line when the keyboard is up: the rest of
  /// the slip and "Saved" under it come into view too.
  static const double _underCaret = 96;

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    final store = CollectionScope.storeOf(context);
    // A session that saves nothing takes no typing: a tap says why.
    final locked = store.readOnly;
    final hint = widget.hint;
    final suffix = widget.suffix;
    final end = widget.textAlign == TextAlign.end;
    TextStyle style(Color color) => pencilLabelStyle(
      context,
      AppTextSizes.field,
      color,
      weight: AppFontWeights.body,
    );
    return CustomPaint(
      painter: FieldPainter(
        context.pencil,
        seed: 2 + pencilHash(widget.index) % 8,
        slip: true,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m + PencilPopUp.slipSlot,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.tap),
          child: Row(
            // The number and its currency share one baseline.
            crossAxisAlignment: suffix == null
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: AppSpacing.s,
            children: [
              Expanded(
                child: MergeSemantics(
                  child: Semantics(
                    label: widget.label,
                    hint: widget.help,
                    child: Stack(
                      alignment: end
                          ? AlignmentDirectional.topEnd
                          : AlignmentDirectional.topStart,
                      children: [
                        if (hint != null)
                          ListenableBuilder(
                            listenable: widget.controller,
                            builder: (context, _) =>
                                widget.controller.text.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: _pad,
                                    ),
                                    child: Text(hint, style: style(c.inkSoft)),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        // The field's own box is the tap target, so the
                        // padding sits inside it: 48 dp tall at least.
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AppSizes.tap,
                          ),
                          child: TextField(
                            key: widget.fieldKey,
                            scrollPadding: const EdgeInsets.only(
                              top: AppSpacing.l,
                              bottom: _underCaret,
                            ),
                            controller: widget.controller,
                            onChanged: widget.onChanged,
                            readOnly: locked,
                            onTap: locked
                                ? () => refuseIfReadOnly(context, store)
                                : null,
                            keyboardType: widget.keyboardType,
                            inputFormatters: widget.inputFormatters,
                            textAlign: widget.textAlign,
                            textCapitalization: widget.textCapitalization,
                            minLines: widget.minLines,
                            maxLines: widget.maxLines,
                            style: style(c.ink),
                            cursorColor: c.ink,
                            decoration: const InputDecoration(
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                vertical: _pad,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (suffix != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: _pad),
                  child: Text(suffix, style: style(c.inkSoft)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "Saved" line of a field: it comes a moment after the last change, and
/// only when the collection file holds that change. It is not there after a
/// failed save.
mixin _SaysSaved<T extends StatefulWidget> on State<T> {
  /// The pause in typing after which the line comes, so a screen reader does
  /// not say it on every letter.
  static const Duration pause = Duration(milliseconds: 1500);

  Timer? _savedTimer;
  int _edit = 0;
  bool _saved = false;

  /// True once the line has been said since the field got the focus.
  bool _said = false;

  /// The text changed. With [stored] false nothing of it was stored (it is no
  /// number yet), so there is nothing to confirm.
  void changed({bool stored = true}) {
    _savedTimer?.cancel();
    final edit = ++_edit;
    if (_saved) {
      _said = true;
      setState(() => _saved = false);
    }
    if (!stored) return;
    final store = CollectionScope.storeOf(context);
    _savedTimer = Timer(pause, () async {
      final written = await store.flushChecked();
      if (written && mounted && edit == _edit) setState(() => _saved = true);
    });
  }

  /// [field] with the line under it. The line keeps its room, so the page
  /// does not move under a finger when it comes.
  Widget withSaved(Widget field, {required String name}) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (focused) {
      if (!focused) _said = false;
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        Visibility(
          visible: _saved,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Semantics(
            liveRegion: !_said,
            container: true,
            child: Text(
              Strings.fieldSaved,
              key: ValueKey('saved-$name'),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _savedTimer?.cancel();
    super.dispose();
  }
}

class _ValueField extends StatefulWidget {
  const _ValueField({
    super.key,
    required this.mugId,
    required this.stored,
    required this.storedCurrency,
    required this.displayCurrency,
    required this.guideEur,
    required this.rates,
  });

  final String mugId;

  /// The stored value, read once when the field appears.
  final num? stored;

  /// The currency code of [stored].
  final String storedCurrency;

  /// The currency chosen in Settings, used when nothing is stored. A value in
  /// another currency shows its conversion into it.
  final DisplayCurrency displayCurrency;

  /// The middle of the catalog range in EUR, or null.
  final num? guideEur;

  /// The rates to convert with: the catalog's, else the built-in ones.
  final EurRates rates;

  @override
  State<_ValueField> createState() => _ValueFieldState();
}

class _ValueFieldState extends State<_ValueField> with _SaysSaved<_ValueField> {
  /// The currency of this field, fixed while the user works in it, so clearing
  /// the text and typing again does not change the currency under them.
  late String _currency = widget.stored == null
      ? widget.displayCurrency.code
      : widget.storedCurrency;

  /// The number now in the field, for the conversion line.
  late num? _amount = widget.stored;

  late final TextEditingController _controller = TextEditingController(
    text: widget.stored == null ? '' : _plain(widget.stored!),
  );

  /// Digits, marks and spaces. An edit with anything else is dropped whole,
  /// so the text and the stored value stay.
  static final _allowed = TextInputFormatter.withFunction(
    (old, edit) => _typable.hasMatch(edit.text) ? edit : old,
  );
  static final _typable = RegExp('^[0-9., \u00a0\u202f]*\$');

  /// 25 for 25.0, else the number with the language's decimal mark. Typing
  /// takes both marks (see [parseAmount]), and the stored number does not change.
  static String _plain(num v) {
    if (v == v.roundToDouble()) return '${v.round()}';
    return L10n.language == 'en' ? '$v' : '$v'.replaceFirst('.', ',');
  }

  /// A value stored by another page of this mug replaces what the field shows,
  /// or the next keystroke would write the old one over it.
  @override
  void didUpdateWidget(_ValueField old) {
    super.didUpdateWidget(old);
    final stored = widget.stored;
    if (stored == old.stored && widget.storedCurrency == old.storedCurrency) {
      return;
    }
    final currency = stored == null
        ? widget.displayCurrency.code
        : widget.storedCurrency;
    // The user's own typing here: the text and the cursor stay.
    if (stored == _amount && (stored == null || currency == _currency)) return;
    _amount = stored;
    _currency = currency;
    _controller.text = stored == null ? '' : _plain(stored);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed(String raw) {
    final store = CollectionScope.storeOf(context);
    if (raw.trim().isEmpty) {
      setState(() => _amount = null);
      store.setValue(widget.mugId, null);
      changed();
      return;
    }
    final typed = parseAmount(raw);
    if (typed == null) return changed(stored: false);
    setState(() => _amount = typed);
    store.setValue(widget.mugId, typed, currency: _currency);
    changed();
  }

  @override
  Widget build(BuildContext context) {
    final guide = widget.guideEur;
    final amount = _amount;
    final rate = eurRateOf(_currency, widget.rates);
    final placeholder = guide == null || rate == null
        ? null
        : (guide * rate).round();
    final field = _SlipField(
      fieldKey: const ValueKey('value-input'),
      label: Strings.worth,
      help: Strings.worthHint(_currency),
      controller: _controller,
      onChanged: _changed,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [_allowed],
      textAlign: TextAlign.end,
      hint: placeholder == null ? null : '$placeholder',
      suffix: _currency,
      index: 4,
    );
    final row = _FactRow(
      label: Strings.worth,
      hint: Strings.forOneMug,
      extra: amount == null
          ? null
          : valueWithConversion(
              amount,
              _currency,
              widget.displayCurrency,
              widget.rates,
            ),
      spoken: false,
      trailing: _stack(context) ? field : SizedBox(width: 152, child: field),
    );
    return withSaved(row, name: 'value');
  }
}

/// The user's free-text note on a mug, owned or on the wishlist.
class _NoteField extends StatefulWidget {
  const _NoteField({super.key, required this.mugId, required this.stored});

  final String mugId;

  /// The stored note.
  final String? stored;

  @override
  State<_NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<_NoteField> with _SaysSaved<_NoteField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.stored ?? '',
  );

  /// A note written on another page of this mug replaces what the field shows,
  /// or the next keystroke would write the old one over it.
  @override
  void didUpdateWidget(_NoteField old) {
    super.didUpdateWidget(old);
    if (widget.stored != old.stored &&
        widget.stored != CollectionEntry.clipNote(_controller.text)) {
      _controller.text = widget.stored ?? '';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        ExcludeSemantics(
          child: Text(Strings.detailNote, style: text.labelLarge),
        ),
        withSaved(
          name: 'note',
          _SlipField(
            fieldKey: const ValueKey('note-input'),
            label: Strings.detailNote,
            controller: _controller,
            onChanged: (t) {
              CollectionScope.storeOf(context).setNote(widget.mugId, t);
              changed();
            },
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            minLines: 3,
            maxLines: 8,
            inputFormatters: [
              LengthLimitingTextInputFormatter(CollectionEntry.maxNoteLength),
            ],
            hint: Strings.noteHint,
            index: 5,
          ),
        ),
      ],
    );
  }
}

/// How many of an owned mug there are in all, with minus and plus: 1 is one
/// mug, the number on the shelf. The entry keeps the copies beyond the first
/// ([extra]). Minus stops at 1: it never takes the mug off the shelf.
class _HowMany extends StatelessWidget {
  const _HowMany({super.key, required this.mugId, required this.extra});

  final String mugId;
  final int extra;

  void _set(BuildContext context, int count) {
    final store = CollectionScope.storeOf(context);
    if (!refuseIfReadOnly(context, store)) store.setDuplicates(mugId, count);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final stepper = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.s,
      children: [
        PencilStickerButton(
          key: const ValueKey('copies-fewer'),
          glyph: PencilGlyph.minus,
          label: Strings.fewerCopies,
          size: DetailBookTokens.stepper,
          index: 0,
          onPressed: extra > 0 ? () => _set(context, extra - 1) : null,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 32),
          child: Semantics(
            liveRegion: true,
            child: Text(
              Strings.number(extra + 1),
              key: const ValueKey('how-many'),
              textAlign: TextAlign.center,
              style: text.titleLarge,
            ),
          ),
        ),
        PencilStickerButton(
          key: const ValueKey('copies-more'),
          glyph: PencilGlyph.plus,
          label: Strings.moreCopies,
          size: DetailBookTokens.stepper,
          index: 1,
          onPressed: extra < CollectionEntry.maxDuplicates
              ? () => _set(context, extra + 1)
              : null,
        ),
      ],
    );
    final row = _FactRow(
      label: Strings.howMany,
      hint: Strings.howManyHint,
      trailing: _stack(context)
          ? Align(alignment: AlignmentDirectional.centerEnd, child: stepper)
          : stepper,
    );
    // From three mugs a small tower of paper mugs stands under it. Always the
    // column, so the buttons are not built anew (and keep the focus) when it
    // comes.
    return Column(
      children: [
        row,
        if (extra + 1 >= CopiesTower.minCopies) CopiesTower(copies: extra + 1),
      ],
    );
  }
}
