// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../widgets/sub_page.dart';

/// The numbers of the collection: tiles with a big number and a label.
// TODO(design): the numbers come from the collection task. "N of M from the
// rough guide": M is the owned mugs, not the catalog (README "Not decided" 4).
class OverviewScreen extends StatelessWidget {
  const OverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final count = CatalogScope.of(context).catalog?.mugs.length ?? 0;
    return SubPage(
      title: Strings.overviewTitle,
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.m),
        children: [
          const _Tile(big: Strings.comingLater, label: Strings.overviewWorth),
          _Tile(big: Strings.number(0), label: Strings.overviewOwned),
          _Tile(big: Strings.number(0), label: Strings.overviewCopies),
          _Tile(big: Strings.number(0), label: Strings.overviewWishlist),
          _Tile(big: Strings.number(count), label: Strings.overviewNotOwned),
          _Tile(big: Strings.number(count), label: Strings.overviewCatalog),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.big, required this.label});

  final String big;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(big, style: text.headlineSmall),
            Text(label, style: text.bodyMedium),
          ],
        ),
      ),
    );
  }
}
