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
                // Night only, in the empty corner of the count row: clear of
                // the chips above and of the first row under it.
                if (Theme.of(context).brightness == Brightness.dark)
                  const PencilDoodle.stars(),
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
                    padding: const EdgeInsets.only(bottom: AppSpacing.l),
                    itemCount: shown.length,
                    itemBuilder: (context, index) {
                      final mug = shown[index];
                      return PopUp(
                        key: ValueKey(mug.id),
                        child: _MugRow(
                          mug: mug,
                          index: index,
                          wished: collection.isWishlisted(mug.id),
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

/// The room around a row: the card lifts and tilts a little, so rows need
/// air like the gallery's cards.
const double _rowGap = 6;

/// Between the status and the edition in a row (a middle dot).
const String _statusJoin = ' \u00b7 ';

/// The picture of a row: the same mug as on the shelf, a little smaller.
const double _mugSize = 64;

/// The width the heart takes at the end of a row, with its margin.
const double _heartSpace = AppSizes.tap + AppSpacing.m;

class _MugRow extends StatelessWidget {
  const _MugRow({required this.mug, required this.index, required this.wished});

  final Mug mug;

  /// The place in the list: seeds the cut of the card, so it stays on scroll.
  final int index;
  final bool wished;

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
    final statusLine = [status, ?edition].join(_statusJoin);
    // The heart sits over the end of the card, not inside it: a button inside
    // a tappable card cannot be reached on its own.
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: _rowGap,
      ),
      child: Stack(
        children: [
          GestureDetector(
            onLongPress: () => showMugMenu(context, mug),
            child: PencilCard(
              index: index,
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.m,
                10,
                _heartSpace,
                10,
              ),
              onTap: () => AppRoutes.openMug(context, mug.id),
              // One button: the name, then what the row shows below it.
              semanticLabel: [mug.name, ?meta, status, ?edition].join(', '),
              child: Semantics(
                customSemanticsActions: {
                  CustomSemanticsAction(label: Strings.menuAction): () =>
                      showMugMenu(context, mug),
                },
                child: ExcludeSemantics(
                  child: Row(
                    spacing: AppSpacing.sm,
                    children: [
                      MugHero(
                        mugId: mug.id,
                        spot: MugHeroSpot.list,
                        child: MugPicture(
                          mug: mug,
                          size: _mugSize,
                          pencilPlaceholder: true,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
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
                            if (meta != null) Text(meta, style: text.bodySmall),
                            // A label tag with no string; it wraps to a
                            // second line at big text sizes.
                            PencilTag(
                              label: statusLine,
                              index: index,
                              hanging: false,
                              maxLines: 2,
                            ),
                          ],
                        ),
                      ),
                    ],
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
    return KeyedSubtree(
      key: ValueKey('wish-${mug.id}'),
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
    );
  }
}
