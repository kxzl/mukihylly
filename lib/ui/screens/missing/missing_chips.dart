// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import '../../ui_scale.dart';
import 'missing_filters.dart';

/// The filters of Not yet owned: a button "Show only..." that names what is
/// chosen and opens the choices, and beside it the Wishlist chip. With large
/// text the wishlist is one of the choices behind the button.
class MissingFilterChips extends StatelessWidget {
  const MissingFilterChips({
    super.key,
    required this.filters,
    required this.onChanged,
    required this.shopKnown,
  });

  final MissingFilters filters;
  final ValueChanged<MissingFilters> onChanged;

  /// False for a catalog that says nothing about the shop: "In shops now" is
  /// then not offered, as it could only show an empty list.
  final bool shopKnown;

  /// The chosen filters in words; [wishlist] counts the wishlist too.
  static List<String> chosen(
    MissingFilters filters, {
    bool wishlist = true,
  }) => [
    if (filters.availability == Availability.shops) Strings.filterShops,
    if (filters.availability == Availability.retired) Strings.filterRetired,
    if (filters.editions.contains(MugEdition.seasonal)) Strings.filterSeasonal,
    if (filters.editions.contains(MugEdition.limited)) Strings.filterLimited,
    if (wishlist && filters.wishlistOnly) Strings.filterWishlist,
  ];

  @override
  Widget build(BuildContext context) {
    final roomy = UiScale.isRoomy(context);
    final names = chosen(filters, wishlist: roomy);
    final button = PencilButton(
      key: const ValueKey('show-only'),
      label: names.isEmpty
          ? Strings.showOnly
          : Strings.showOnlyChosen(names.join(', ')),
      primary: false,
      maxLines: 3,
      tight: true,
      onPressed: () => _open(context, roomy),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.xs,
      ),
      child: roomy
          ? SizedBox(width: double.infinity, child: button)
          : Row(
              spacing: AppSpacing.s,
              children: [
                Expanded(child: button),
                _wishlistChip(filters, onChanged),
              ],
            ),
    );
  }

  static Widget _wishlistChip(
    MissingFilters filters,
    ValueChanged<MissingFilters> onChanged,
  ) => PencilChip(
    index: 5,
    label: Strings.filterWishlist,
    selected: filters.wishlistOnly,
    glyph: filters.wishlistOnly
        ? PencilGlyph.wishlistFilled
        : PencilGlyph.wishlistOutline,
    onSelected: (_) => onChanged(filters.toggleWishlist()),
  );

  Future<void> _open(BuildContext context, bool roomy) {
    var current = filters;
    return showPencilDialog<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          void change(MissingFilters next) {
            setState(() => current = next);
            onChanged(next);
          }

          // "All" is ticked only when nothing in this list narrows it.
          final all =
              current.availability == Availability.all &&
              current.editions.isEmpty &&
              !(roomy && current.wishlistOnly);
          var index = 0;
          PencilChip chip(String label, bool selected, MissingFilters next) =>
              PencilChip(
                index: index++,
                label: label,
                selected: selected,
                onSelected: (_) => change(next),
              );
          return PencilNoteDialog(
            title: Strings.showOnly,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.s,
              children: [
                chip(
                  Strings.filterAll,
                  all,
                  MissingFilters(wishlistOnly: !roomy && current.wishlistOnly),
                ),
                if (shopKnown)
                  chip(
                    Strings.filterShops,
                    current.availability == Availability.shops,
                    current.withAvailability(Availability.shops),
                  ),
                chip(
                  Strings.filterRetired,
                  current.availability == Availability.retired,
                  current.withAvailability(Availability.retired),
                ),
                chip(
                  Strings.filterSeasonal,
                  current.editions.contains(MugEdition.seasonal),
                  current.toggleEdition(MugEdition.seasonal),
                ),
                chip(
                  Strings.filterLimited,
                  current.editions.contains(MugEdition.limited),
                  current.toggleEdition(MugEdition.limited),
                ),
                if (roomy) _wishlistChip(current, change),
              ],
            ),
            actions: [
              PencilButton(
                label: Strings.showOnlyDone,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          );
        },
      ),
    );
  }
}
