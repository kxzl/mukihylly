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
import '../../widgets/catalog_pending.dart';
import '../../widgets/long_press_hint.dart';
import '../../widgets/catalog_mug_image.dart';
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
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _Plate(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 1,
                ),
                child: Text(Strings.mugCount(shown.length)),
              ),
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
                    itemCount: shown.length,
                    itemBuilder: (context, index) {
                      final mug = shown[index];
                      return PopUp(
                        key: ValueKey(mug.id),
                        child: _MugRow(
                          mug: mug,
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
        vertical: AppSpacing.xs,
      ),
      child: _Plate(
        child: TextField(
          key: const ValueKey('missing-search'),
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: Strings.searchHint,
            // The field gives its prefix a 48 px box: centre the 24 px icon in it.
            prefixIcon: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: PencilIcon(PencilGlyph.search),
            ),
          ),
        ),
      ),
    );
  }
}

class _MugRow extends StatelessWidget {
  const _MugRow({required this.mug, required this.wished});

  final Mug mug;
  final bool wished;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final meta = Strings.mugMeta(mug.year, mug.series);
    final retired = mug.retired;
    return _Plate(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.m, vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              customSemanticsActions: {
                CustomSemanticsAction(label: Strings.menuAction): () =>
                    showMugMenu(context, mug),
              },
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadii.m),
                onTap: () => AppRoutes.openMug(context, mug.id),
                onLongPress: () => showMugMenu(context, mug),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.m,
                    vertical: AppSpacing.xs + 2,
                  ),
                  child: Row(
                    spacing: AppSpacing.sm,
                    children: [
                      MugHero(
                        mugId: mug.id,
                        spot: MugHeroSpot.list,
                        child: CatalogMugImage(mug: mug, size: 48),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: AppSpacing.xs,
                          children: [
                            Text(mug.name, style: text.titleSmall),
                            if (meta != null) Text(meta, style: text.bodySmall),
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: [
                                _Tag(
                                  retired == null
                                      ? Strings.inShops
                                      : Strings.retiredIn(retired),
                                ),
                                if (mug.isSeasonalOrLimited)
                                  _Tag(Strings.edition(mug.edition)),
                              ],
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
          IconButton(
            key: ValueKey('wish-${mug.id}'),
            tooltip: wished ? Strings.wishRemove : Strings.wishAdd,
            onPressed: () => toggleMark(context, mug.id, Mark.wishlist),
            icon: MarkHop(
              active: wished,
              // The outline stays; the filled heart is the tag that pops or
              // fades in.
              tag: const PencilIcon(PencilGlyph.wishlistFilled),
              child: const PencilIcon(PencilGlyph.wishlistOutline),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
    );
  }
}

/// A paper plate behind text that sits on a scene: card paper at 88 percent
/// (the theme's `plate`), a flat colour with rounded corners. It is a [Material],
/// so the ripple of a row inside it draws on top of the plate.
class _Plate extends StatelessWidget {
  const _Plate({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Padding(
      padding: margin,
      child: Material(
        color: colors.plate,
        borderRadius: BorderRadius.circular(AppRadii.m),
        clipBehavior: Clip.none,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppSticker.tagRadius,
        border: Border.all(color: colors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs + 2,
          vertical: 1,
        ),
        child: Text(label, style: Theme.of(context).textTheme.labelSmall),
      ),
    );
  }
}
