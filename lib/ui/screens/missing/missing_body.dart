import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../models/app_settings.dart';
import '../../../models/catalog.dart';
import '../../../models/collection_entry.dart';
import '../../../data/collection_store.dart';
import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../catalog_scope.dart';
import '../../collection_scope.dart';
import '../../motion/motion.dart';
import '../../routes.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../../widgets/catalog_pending.dart';
import '../../widgets/long_press_hint.dart';
import '../../widgets/mug_picture.dart';
import '../../widgets/mug_menu.dart';
import '../../widgets/toggle_mark.dart';
import '../home_screen.dart';
import 'all_owned.dart';
import 'missing_chips.dart';
import 'missing_filters.dart';

/// The Not yet owned page: the catalog without the owned mugs, in the order of
/// the sort setting, with a search over the names and the two filter groups.
/// A mug on the wishlist stays in the list. Pressing and holding a row opens
/// the quick actions menu. When every mug is owned it shows [AllOwnedPanel].
class MissingBody extends StatefulWidget {
  const MissingBody({super.key, this.wishlistOnly = false});

  /// Start with the Wishlist chip on.
  final bool wishlistOnly;

  @override
  State<MissingBody> createState() => _MissingBodyState();
}

class _MissingBodyState extends State<MissingBody> {
  String _query = '';
  late MissingFilters _filters = MissingFilters(
    wishlistOnly: widget.wishlistOnly,
  );

  // The sorted list of not owned mugs is rebuilt only when its inputs change,
  // not on every wishlist tap.
  Catalog? _forCatalog;
  Set<String> _forOwned = const {};
  SortOrder? _forSort;
  List<Mug> _notOwned = const [];

  // The placeholder colour of each mug of [_notOwned], by id. From the whole
  // sorted list, never from the rows a filter or the lazy list shows, so a
  // mug keeps its colour while the user searches or scrolls (decision O).
  Map<String, int> _slots = const {};

  List<Mug> _base(Catalog catalog, CollectionState collection) {
    final owned = collection.ownedIds.toSet();
    final sort = collection.settings.sort;
    if (!identical(catalog, _forCatalog) ||
        sort != _forSort ||
        owned.length != _forOwned.length ||
        !owned.containsAll(_forOwned)) {
      _forCatalog = catalog;
      _forSort = sort;
      _forOwned = owned;
      _notOwned = sortedMugs(
        catalog.mugs.where((m) => !owned.contains(m.id)),
        sort,
      );
      final slots = MugPicture.placeholderSlots(_notOwned);
      _slots = {
        for (var i = 0; i < slots.length; i++) _notOwned[i].id: slots[i],
      };
    }
    return _notOwned;
  }

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    if (catalog == null) return CatalogPending(state: state);
    final collection = CollectionScope.of(context);
    final base = _base(catalog, collection);
    final Widget content;
    if (base.isEmpty) {
      content = const AllOwnedPanel();
    } else {
      final lower = _query.trim().toLowerCase();
      final shown = [
        for (final m in base)
          if (_filters.allows(m, wishlisted: collection.isWishlisted(m.id)) &&
              matchesQuery(m, lower))
            m,
      ];
      content = Column(
        children: [
          PopUp(
            child: _SearchField(
              onChanged: (text) => setState(() => _query = text),
            ),
          ),
          PopUp(
            child: MissingFilterChips(
              filters: _filters,
              onChanged: (next) => setState(() => _filters = next),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
            child: Row(
              children: [
                PencilTag(
                  label: Strings.mugCount(shown.length),
                  hanging: false,
                ),
                const Spacer(),
              ],
            ),
          ),
          const LongPressHint(),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text(
                      lower.isEmpty ? Strings.noMatchFilters : Strings.noMatch,
                    ),
                  )
                : ListView.builder(
                    // The nav strip lies over the page: the rows slide under
                    // it, and the last one scrolls clear of it.
                    padding: EdgeInsets.only(
                      bottom: math.max(HomeNavInset.of(context), AppSpacing.l),
                    ),
                    itemCount: shown.length,
                    itemBuilder: (context, index) {
                      final mug = shown[index];
                      return PopUp(
                        key: ValueKey(mug.id),
                        child: _MugRow(
                          mug: mug,
                          index: index,
                          wished: collection.isWishlisted(mug.id),
                          slot: _slots[mug.id],
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    }
    return PopUpScope(child: content);
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.s,
      ),
      child: PencilTextField(
        key: const ValueKey('missing-search'),
        hint: Strings.searchHint,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
      ),
    );
  }
}

/// The room around a row: the card tilts a little and the mug stands above
/// it, so rows need air like the gallery's cards.
const double _rowGap = 6;

/// How far the mug stands above the top edge of its card, like a cut-out
/// standing in a slot.
const double _mugRise = 8;

/// The share of the page width a row card takes (the rest shows the scene).
const double _cardWidthFactor = 0.92;

/// How far a card is pushed left or right in turn, by index.
const double _cardOffset = 6;

/// The top and bottom padding inside a card.
const double _cardPadV = 10;

/// Between the year, series, status and edition in a row (a middle dot).
const String _statusJoin = ' \u00b7 ';

/// The picture of a row: the same mug as on the shelf, a little smaller.
const double _mugSize = 64;

/// The room the mug takes in the card's layout: its foot stands in the card,
/// the rest of it (the [_mugRise] above the edge and the padding) rises over
/// the card's top.
const double _mugSlot = _mugSize - _mugRise - _cardPadV;

/// The width the heart takes at the end of a row, with its margin.
const double _heartSpace = AppSizes.tap + AppSpacing.m;

class _MugRow extends StatelessWidget {
  const _MugRow({
    required this.mug,
    required this.index,
    required this.wished,
    this.slot,
  });

  final Mug mug;

  /// The place in the list: seeds the cut of the card, so it stays on scroll.
  final int index;
  final bool wished;

  /// The placeholder colour slot of the mug in the whole sorted list.
  final int? slot;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final meta = Strings.mugMeta(mug.year, mug.series);
    final retired = mug.retired;
    final status = retired == null
        ? Strings.inShops
        : Strings.retiredIn(retired);
    final edition = mug.isSeasonalOrLimited
        ? Strings.edition(mug.edition)
        : null;
    // The status is a quiet part of the meta line, not a tag: a tag in every
    // row reads as a button.
    final metaLine = [
      if (mug.year != null) '${mug.year}',
      ?mug.series,
      status,
      ?edition,
    ].join(_statusJoin);
    // The heart sits over the end of the card, not inside it: a button inside
    // a tappable card cannot be reached on its own.
    // The card tilts its paper by this angle for its index; the contents turn
    // back by the same angle, so the words and the mug stay straight.
    final tilt = pencilTilt(
      index,
      PencilTokens.textCardTiltMin,
      PencilTokens.textCardTiltMax,
    );
    final side = index.isEven ? -_cardOffset : _cardOffset;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.m,
        _rowGap + _mugRise,
        AppSpacing.m,
        _rowGap,
      ),
      child: Transform.translate(
        offset: Offset(side, 0),
        child: FractionallySizedBox(
          widthFactor: _cardWidthFactor,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              GestureDetector(
                onLongPress: () => showMugMenu(context, mug),
                // The paper tilts, the text turns back the same angle: the
                // words stay straight (a tilt this small moves them under
                // a dp).
                child: PencilCard(
                  index: index,
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.m,
                    _cardPadV,
                    _heartSpace,
                    _cardPadV,
                  ),
                  onTap: () =>
                      AppRoutes.openMug(context, mug.id, placeholderSlot: slot),
                  // One button: the name, then what the row shows below it.
                  semanticLabel: [mug.name, ?meta, status, ?edition].join(', '),
                  child: Transform.rotate(
                    angle: -tilt,
                    child: Semantics(
                      customSemanticsActions: {
                        CustomSemanticsAction(label: Strings.menuAction): () =>
                            showMugMenu(context, mug),
                      },
                      child: ExcludeSemantics(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: AppSpacing.sm,
                          children: [
                            // The mug stands in a slot: its foot in the
                            // card, its top above the card's edge.
                            SizedBox(
                              width: _mugSize,
                              height: _mugSlot,
                              child: OverflowBox(
                                alignment: Alignment.bottomCenter,
                                minHeight: _mugSize,
                                maxHeight: _mugSize,
                                child: MugHero(
                                  mugId: mug.id,
                                  spot: MugHeroSpot.list,
                                  child: MugPicture(
                                    mug: mug,
                                    size: _mugSize,
                                    pencilPlaceholder: true,
                                    placeholderSlot: slot,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: _mugSlot,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    spacing: AppSpacing.xs,
                                    children: [
                                      Text(
                                        mug.name,
                                        style: pencilLabelStyle(
                                          context,
                                          AppTextSizes.button,
                                          context.pencil.colors.ink,
                                        ),
                                      ),
                                      Text(metaLine, style: text.bodySmall),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.directional(
                textDirection: Directionality.of(context),
                end: AppSpacing.sm,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _Heart(mug: mug, wished: wished),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The wishlist heart: a kit sticker button. The outline stays; the filled
/// heart is the tag that pops or fades in.
class _Heart extends StatelessWidget {
  const _Heart({required this.mug, required this.wished});

  final Mug mug;
  final bool wished;

  static const double _glyph = AppSizes.tap * 0.55;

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
            glyph: PencilGlyph.wishlistOutline,
            label: wished ? Strings.wishRemove : Strings.wishAdd,
            onPressed: () => toggleMark(context, mug.id, Mark.wishlist),
          ),
        ),
      ),
    );
  }
}
