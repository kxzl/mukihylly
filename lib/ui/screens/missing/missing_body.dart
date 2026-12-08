// ignore: deprecated_member_use
import 'package:flutter/material.dart';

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
import '../../widgets/catalog_pending.dart';
import '../../widgets/mug_image.dart';
import '../../widgets/toggle_mark.dart';
import 'missing_filters.dart';

/// The Not yet owned page: the catalog without the owned mugs, in the order of
/// the sort setting, with a search over the names and the two filter groups.
/// A mug on the wishlist stays in the list (README "Not decided" 5).
// TODO(design): the prototype has no quick "I own it" action in the list, only
// the wishlist heart (README "Not decided" 5 and 6). Owning a mug takes the
// detail screen.
class MissingBody extends StatefulWidget {
  const MissingBody({super.key});

  @override
  State<MissingBody> createState() => _MissingBodyState();
}

class _MissingBodyState extends State<MissingBody> {
  String _query = '';
  MissingFilters _filters = const MissingFilters();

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
      content = const Center(child: PopUp(child: Text(Strings.allOwned)));
    } else {
      final lower = _query.trim().toLowerCase();
      final shown = [
        for (final m in base)
          if (_filters.allows(m) && matchesQuery(m, lower)) m,
      ];
      content = Column(
        children: [
          PopUp(
            child: _SearchField(
              onChanged: (text) => setState(() => _query = text),
            ),
          ),
          PopUp(
            child: _FilterChips(
              filters: _filters,
              onChanged: (next) => setState(() => _filters = next),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(Strings.mugCount(shown.length)),
            ),
          ),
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
      child: TextField(
        key: const ValueKey('missing-search'),
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(
          hintText: Strings.searchHint,
          prefixIcon: Icon(Icons.search),
        ),
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.filters, required this.onChanged});

  final MissingFilters filters;
  final ValueChanged<MissingFilters> onChanged;

  static const _availability = {
    Availability.all: Strings.filterAll,
    Availability.shops: Strings.filterShops,
    Availability.retired: Strings.filterRetired,
  };

  static const _editions = {
    MugEdition.seasonal: Strings.filterSeasonal,
    MugEdition.limited: Strings.filterLimited,
  };

  @override
  Widget build(BuildContext context) {
    // A Wrap, so every chip is on screen on a narrow phone.
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.xs,
      ),
      child: Wrap(
        spacing: AppSpacing.s,
        runSpacing: AppSpacing.xs,
        children: [
          for (final entry in _availability.entries)
            ChoiceChip(
              label: Text(entry.value),
              // All is lit only when no filter at all is on, and clears them.
              selected: entry.key == Availability.all
                  ? filters.isAll
                  : filters.availability == entry.key,
              onSelected: (_) => onChanged(
                entry.key == Availability.all
                    ? const MissingFilters()
                    : filters.withAvailability(entry.key),
              ),
            ),
          for (final entry in _editions.entries)
            FilterChip(
              label: Text(entry.value),
              selected: filters.editions.contains(entry.key),
              onSelected: (_) => onChanged(filters.toggleEdition(entry.key)),
            ),
        ],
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
    final colors = context.appColors;
    final meta = Strings.mugMeta(mug.year, mug.series);
    final retired = mug.retired;
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => AppRoutes.openMug(context, mug.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.m,
                vertical: AppSpacing.s,
              ),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  // TODO(design): mug pictures come with the image pack.
                  const MugImage(image: null, size: 48),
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
        IconButton(
          key: ValueKey('wish-${mug.id}'),
          tooltip: wished ? Strings.wishRemove : Strings.wishAdd,
          onPressed: () => toggleMark(context, mug.id, Mark.wishlist),
          icon: MarkHop(
            active: wished,
            // The outline stays; the filled heart is the tag that pops or
            // fades in.
            tag: Icon(Icons.favorite, color: colors.heart),
            child: Icon(
              Icons.favorite_border,
              color: wished ? colors.heart : colors.ink,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
      ],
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
