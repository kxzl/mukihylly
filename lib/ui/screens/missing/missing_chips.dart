// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../models/mug.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../icons/pencil_icons.dart';
import '../../pencil/pencil.dart';
import 'missing_filters.dart';

/// The two chip rows of Not yet owned, as kit chips. Row one is the
/// availability: exactly one is lit, and All is lit only when no other
/// availability is. Row two is the edition (Seasonal, Limited, any of them)
/// and the Wishlist toggle. Each row is a single line that scrolls sideways on
/// its own if it does not fit, so a narrow phone or a big font never wraps a
/// row into a third.
class MissingFilterChips extends StatelessWidget {
  const MissingFilterChips({
    super.key,
    required this.filters,
    required this.onChanged,
  });

  final MissingFilters filters;
  final ValueChanged<MissingFilters> onChanged;

  static Map<Availability, String> get _availability => {
    Availability.all: Strings.filterAll,
    Availability.shops: Strings.filterShops,
    Availability.retired: Strings.filterRetired,
  };

  static Map<MugEdition, String> get _editions => {
    MugEdition.seasonal: Strings.filterSeasonal,
    MugEdition.limited: Strings.filterLimited,
  };

  @override
  Widget build(BuildContext context) {
    var index = 0;
    return Column(
      // Full width, so the rows sit at the left edge like the page title.
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChipRow(
          key: const ValueKey('chips-availability'),
          children: [
            for (final entry in _availability.entries)
              PencilChip(
                index: index++,
                label: entry.value,
                selected: filters.availability == entry.key,
                onSelected: (_) =>
                    onChanged(filters.withAvailability(entry.key)),
              ),
          ],
        ),
        _ChipRow(
          key: const ValueKey('chips-edition'),
          children: [
            for (final entry in _editions.entries)
              PencilChip(
                index: index++,
                label: entry.value,
                selected: filters.editions.contains(entry.key),
                onSelected: (_) => onChanged(filters.toggleEdition(entry.key)),
              ),
            PencilChip(
              index: index++,
              label: Strings.filterWishlist,
              selected: filters.wishlistOnly,
              glyph: filters.wishlistOnly
                  ? PencilGlyph.wishlistFilled
                  : PencilGlyph.wishlistOutline,
              onSelected: (_) => onChanged(filters.toggleWishlist()),
            ),
          ],
        ),
      ],
    );
  }
}

/// A group of chips that wraps onto more lines when it is wider than the
/// screen, so no chip hides off the edge at large sizes.
class _ChipRow extends StatelessWidget {
  const _ChipRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.xs,
      ),
      child: Wrap(
        spacing: AppSpacing.s,
        runSpacing: AppSpacing.s,
        children: children,
      ),
    );
  }
}
