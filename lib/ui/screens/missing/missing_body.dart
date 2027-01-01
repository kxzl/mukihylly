// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../models/app_settings.dart';
import '../../../models/catalog.dart';
import '../../../models/collection_entry.dart';
import '../../../data/collection_store.dart';
import '../../../l10n/l10n.dart';
import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../book/book.dart';
import '../../catalog_scope.dart';
import '../../collection_scope.dart';
import '../../motion/motion.dart';
import '../../routes.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../../widgets/catalog_pending.dart';
import '../../widgets/pet_critter.dart';
import '../../widgets/pictures_offer.dart';
import '../../widgets/mug_menu.dart';
import '../../widgets/mug_picture.dart';
import '../../widgets/toggle_mark.dart';
import '../../widgets/unread_card.dart';
import '../../widgets/whole_name.dart';
import '../../ui_scale.dart';
import '../shelf/home_gags.dart';
import 'all_owned.dart';
import 'dotted_rule.dart';
import 'missing_chips.dart';
import 'missing_filters.dart';

/// The Not yet owned page, as the slivers of its book page: the catalog
/// without the owned mugs, in the order of the sort setting, under a "Find a
/// mug" button (the search over all mugs) and the filters. A mug on the
/// wishlist stays in the list. Rows are printed on the page (name, meta, a dotted rule); the
/// die-cut mug in its slot and the heart disc stand up. Pressing and holding a
/// row opens the quick actions menu. When every mug is owned it shows
/// [AllOwnedPanel]. The page ([BookPage]) owns the scroll and the room at the
/// foot: the list adds no bottom padding.
class MissingBody extends StatefulWidget {
  const MissingBody({super.key, this.wishlistOnly = false});

  /// Start with the Wishlist chip on.
  final bool wishlistOnly;

  @override
  State<MissingBody> createState() => _MissingBodyState();
}

class _MissingBodyState extends State<MissingBody> {
  late MissingFilters _filters = MissingFilters(
    wishlistOnly: widget.wishlistOnly,
  );

  // The sorted list of not owned mugs is rebuilt only when its inputs change,
  // not on every wishlist tap.
  Catalog? _forCatalog;
  Set<String> _forOwned = const {};
  SortOrder? _forSort;
  String? _forLanguage;
  List<Mug> _notOwned = const [];

  @override
  void didUpdateWidget(MissingBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Home took back the Wishlist filter its shortcut had set.
    if (oldWidget.wishlistOnly &&
        !widget.wishlistOnly &&
        _filters.wishlistOnly) {
      _filters = _filters.toggleWishlist();
    }
  }

  List<Mug> _base(Catalog catalog, CollectionState collection) {
    final owned = collection.ownedIds.toSet();
    final sort = collection.settings.sort;
    if (!identical(catalog, _forCatalog) ||
        sort != _forSort ||
        L10n.language != _forLanguage ||
        owned.length != _forOwned.length ||
        !owned.containsAll(_forOwned)) {
      _forCatalog = catalog;
      _forSort = sort;
      _forLanguage = L10n.language;
      _forOwned = owned;
      _notOwned = sortedMugs(
        catalog.mugs.where((m) => !owned.contains(m.id)),
        sort,
      );
    }
    return _notOwned;
  }

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    if (catalog == null) {
      return SliverToBoxAdapter(child: CatalogPending(state: state));
    }
    final collection = CollectionScope.of(context);
    final base = _base(catalog, collection);
    if (base.isEmpty) {
      return const SliverToBoxAdapter(child: AllOwnedPanel());
    }
    final shown = [
      for (final m in base)
        if (_filters.allows(m, wishlisted: collection.isWishlisted(m.id))) m,
    ];
    final roomy = UiScale.isRoomy(context);
    return SliverMainAxisGroup(
      slivers: [
        if (CollectionScope.storeOf(context).marksUnknown)
          const SliverToBoxAdapter(child: UnreadCard(stays: true)),
        const SliverToBoxAdapter(child: PicturesOffer.missing()),
        SliverToBoxAdapter(
          // With large text the words of the buttons stop growing sooner, and
          // with larger still the count is left out: the first mug comes first.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: roomy ? UiScale.roomyButtonText : double.infinity,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.m,
                    AppSpacing.s,
                    AppSpacing.m,
                    AppSpacing.xs,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: PencilButton(
                      key: const ValueKey('missing-find'),
                      label: Strings.findMug,
                      glyph: PencilGlyph.search,
                      primary: false,
                      maxLines: 2,
                      onPressed: () =>
                          Navigator.of(context).pushNamed(AppRoutes.find),
                    ),
                  ),
                ),
                MissingFilterChips(
                  filters: _filters,
                  onChanged: (next) => setState(() => _filters = next),
                  shopKnown: catalog.mugs.any((m) => m.shop != null),
                ),
                // Printed: the count is a line of text, not a tag.
                if (UiScale.textFactorOf(context) < BookTokens.largeTextScale)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.m,
                      vertical: AppSpacing.xs,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        Strings.mugCount(shown.length),
                        style: pencilLabelStyle(
                          context,
                          AppTextSizes.bodySmall,
                          context.pencil.colors.ink,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (shown.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.l),
              child: Column(
                spacing: AppSpacing.m,
                children: [
                  Text(
                    _filters.wishlistOnly &&
                            !base.any((m) => collection.isWishlisted(m.id))
                        ? Strings.wishlistEmpty
                        : Strings.noMatchFilters,
                    textAlign: TextAlign.center,
                  ),
                  PencilButton(
                    label: Strings.showAll,
                    primary: false,
                    onPressed: () =>
                        setState(() => _filters = const MissingFilters()),
                  ),
                ],
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: shown.length,
            itemBuilder: (context, index) {
              final mug = shown[index];
              return _MugRow(
                key: ValueKey(mug.id),
                mug: mug,
                index: index,
                wished: collection.isWishlisted(mug.id),
              );
            },
          ),
      ],
    );
  }
}

/// Between the year, series, status and edition in a row (a middle dot).
const String _statusJoin = ' \u00b7 ';

/// The bird's box: the plan's 48 dp times 1.3.
const double _birdSize = 62;

/// The width the heart takes at the end of a row, with its margin.
const double _heartSpace = _heartSize + AppSpacing.s;

/// The heart disc: a 58 dp target with a 32 dp glyph.
const double _heartSize = 58;

/// One mug of the list, printed on the page: the die-cut mug stands on the
/// left, the name and the meta line are text, the heart disc stands on the
/// right and a dotted rule closes the row. A whole row is one button; the
/// heart is a button of its own beside it (not inside it).
class _MugRow extends StatelessWidget {
  const _MugRow({
    super.key,
    required this.mug,
    required this.index,
    required this.wished,
  });

  final Mug mug;

  /// The place in the list: the stand-up order of its pieces.
  final int index;
  final bool wished;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final retired = mug.retired;
    final year = mug.year;
    final coming =
        year != null &&
            retired == null &&
            year > CollectionScope.storeOf(context).currentYear
        ? Strings.comingIn(year)
        : null;
    final meta = coming == null
        ? Strings.mugMeta(year, mug.localSeries)
        : [coming, ?mug.localSeries].join(', ');
    // No "in shops now": an empty retired year does not mean that.
    final status = retired == null ? null : Strings.retiredIn(retired);
    final edition = mug.isSeasonalOrLimited
        ? Strings.edition(mug.edition)
        : null;
    // The status is a quiet part of the meta line, not a tag: a tag in every
    // row reads as a button.
    final metaLine = [
      ?coming ?? year?.toString(),
      ?mug.localSeries,
      ?status,
      ?edition,
    ].join(_statusJoin);
    // With large text the picture comes first and the words have the width
    // under it.
    final roomy = UiScale.isRoomy(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        WholeName(
          mug.localName,
          joints: mug.nameJoints,
          style: pencilLabelStyle(
            context,
            AppTextSizes.button,
            context.pencil.colors.ink,
          ),
        ),
        Text(metaLine, style: text.bodySmall),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        HomeBookTokens.missingRowPad,
        AppSpacing.m,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: roomy
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              Expanded(
                child: GestureDetector(
                  // A touch shortcut; a screen reader gets the "Menu" action
                  // below, so this detector adds no unlabelled node.
                  excludeFromSemantics: true,
                  onLongPress: () => showMugMenu(context, mug),
                  child: PencilPressable(
                    onTap: () => AppRoutes.openMug(context, mug.id),
                    // One button: the name, then what the row shows below it.
                    semanticLabel: [
                      mug.localName,
                      ?meta,
                      ?status,
                      ?edition,
                    ].join(', '),
                    builder: (context, press, lift, focused) => Semantics(
                      customSemanticsActions: {
                        CustomSemanticsAction(label: Strings.menuAction): () =>
                            showMugMenu(context, mug),
                      },
                      child: ExcludeSemantics(
                        child: Flex(
                          direction: roomy ? Axis.vertical : Axis.horizontal,
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: roomy
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.center,
                          spacing: AppSpacing.sm,
                          children: [
                            PencilLiftChild(
                              press: press,
                              lift: lift,
                              child: _RowMug(mug: mug, index: index),
                            ),
                            if (roomy) words else Expanded(child: words),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: _heartSpace,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      StandUp(
                        depth: BookDepth.floor,
                        order: index,
                        child: _Heart(mug: mug, wished: wished),
                      ),
                      // The bird's spot: perched on the heart disc of the
                      // first row, in the free corner beside the printed
                      // count, never over a name.
                      if (index == 0)
                        Positioned(
                          bottom: _heartSize - 6,
                          right: -(_birdSize - _heartSize) / 2,
                          child: BookGag(
                            spot: HomeGags.missingHeart,
                            interactive: true,
                            child: StandUp(
                              depth: BookDepth.floor,
                              child: PetCritter(
                                PencilCritterKind.bird,
                                label: Strings.petBirdLabel,
                                size: Size.square(_birdSize),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: HomeBookTokens.missingRowPad),
          const DottedRule(),
        ],
      ),
    );
  }
}

/// The die-cut mug of a row, in its slot: the same mug as on the shelf, a
/// little smaller.
class _RowMug extends StatelessWidget {
  const _RowMug({required this.mug, required this.index});

  final Mug mug;
  final int index;

  @override
  Widget build(BuildContext context) {
    return StandUp(
      depth: BookDepth.floor,
      order: index,
      child: SizedBox.square(
        dimension: HomeBookTokens.missingMug,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            MugHero(
              mugId: mug.id,
              spot: MugHeroSpot.list,
              child: MugPicture(
                mug: mug,
                size: HomeBookTokens.missingMug,
                dieCut: true,
                colour: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The wishlist heart: a kit sticker button, a disc that stands. The outline stays; the filled
/// heart is the tag that pops or fades in.
class _Heart extends StatelessWidget {
  const _Heart({required this.mug, required this.wished});

  final Mug mug;
  final bool wished;

  static const double _glyph = AppIconSizes.medium;

  @override
  Widget build(BuildContext context) {
    // The stars play once when a tap fills the heart (decision N).
    return KeyedSubtree(
      key: ValueKey('wish-${mug.id}'),
      child: PencilStarBurst(
        filled: wished,
        child: MarkHop(
          active: wished,
          tag: const IgnorePointer(
            child: Padding(
              padding: EdgeInsets.only(bottom: 1),
              child: PencilIcon(PencilGlyph.wishlistFilled, size: _glyph),
            ),
          ),
          child: PencilStickerButton(
            size: _heartSize,
            glyph: PencilGlyph.wishlistOutline,
            label: wished
                ? Strings.wishRemoveFor(mug.localName)
                : Strings.wishAddFor(mug.localName),
            onPressed: () => toggleMark(context, mug.id, Mark.wishlist),
          ),
        ),
      ),
    );
  }
}
