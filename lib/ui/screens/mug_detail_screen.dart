// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/coming_later.dart';
import '../widgets/mug_image.dart';
import '../widgets/sub_page.dart';

/// The detail screen of one mug, found in the catalog by [mugId].
class MugDetailScreen extends StatelessWidget {
  const MugDetailScreen({super.key, required this.mugId});

  final String mugId;

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    final Widget body;
    if (catalog == null) {
      body = CatalogPending(state: state);
    } else {
      final mug = catalog.mugs.where((m) => m.id == mugId).firstOrNull;
      body = mug == null
          ? const Center(child: Text(Strings.mugNotFound))
          : _MugBody(mug: mug);
    }
    return SubPage(title: Strings.detailTitle, body: body);
  }
}

class _MugBody extends StatelessWidget {
  const _MugBody({required this.mug});

  final Mug mug;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final year = mug.year;
    final series = mug.series;
    final retired = mug.retired;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.m),
      children: [
        const Center(child: MugImage(image: null, size: 160)),
        const SizedBox(height: AppSpacing.m),
        Text(mug.name, style: text.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: AppSpacing.m),
        if (year != null) _Fact(Strings.detailYear, '$year'),
        if (series != null) _Fact(Strings.detailSeries, series),
        _Fact(Strings.detailEdition, Strings.edition(mug.edition)),
        _Fact(
          Strings.detailStatus,
          retired == null ? Strings.inShops : Strings.retiredIn(retired),
        ),
        const SizedBox(height: AppSpacing.m),
        // TODO(design): marks, value and copies controls come with the
        // collection task. The Owned button is the only quick way to own a mug
        // for now (README "Not decided" 5 and 6). Mugs with no value could nudge
        // the user to type one (README "Not decided" 10).
        Row(
          spacing: AppSpacing.s,
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () => showComingLater(context),
                child: const Text(Strings.markOwned),
              ),
            ),
            Expanded(
              child: OutlinedButton(
                onPressed: () => showComingLater(context),
                child: const Text(Strings.markWishlist),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodySmall)),
          Text(value, style: text.bodyLarge),
        ],
      ),
    );
  }
}
