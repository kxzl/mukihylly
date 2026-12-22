// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/scan_adder.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../widgets/mug_picture.dart';
import '../widgets/suggested_price.dart';
import '../widgets/sub_page.dart';
import '../widgets/whole_name.dart';

/// What a scan session added, after Done: one row per mug with its picture
/// (the user's own cut-out), name and year, and "x2" when a mug was added more
/// than once. A mug whose add was one more copy of one the user already owned
/// says so. [added] lists every add, oldest first.
class ScanSummaryScreen extends StatelessWidget {
  const ScanSummaryScreen({super.key, required this.added});

  final List<ScanAdded> added;

  static const double _picture = 64;

  @override
  Widget build(BuildContext context) {
    final catalog = CatalogScope.of(context).catalog;
    final times = <String, int>{};
    final extra = <String>{};
    for (final a in added) {
      times[a.mugId] = (times[a.mugId] ?? 0) + 1;
      if (a.copy) extra.add(a.mugId);
    }
    final mugs = <(Mug, int)>[
      for (final e in times.entries)
        if (catalog?.mugs.where((m) => m.id == e.key).firstOrNull
            case final Mug m)
          (m, e.value),
    ];
    final text = Theme.of(context).textTheme;
    return SubPage.slivers(
      title: Strings.scanSummaryTitle,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.m),
            child: Center(
              child: PencilTag(
                key: const ValueKey('scan-summary-count'),
                label: Strings.scanCount(added.length),
                hanging: false,
              ),
            ),
          ),
        ),
        SliverList.builder(
          itemCount: mugs.length,
          itemBuilder: (context, i) {
            final (mug, copies) = mugs[i];
            final meta = Strings.mugMeta(mug.year, mug.localSeries);
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: PencilCard(
                key: ValueKey('scan-added-${mug.id}'),
                index: i,
                padding: const EdgeInsets.all(AppSpacing.s),
                child: Row(
                  spacing: AppSpacing.m,
                  children: [
                    MugPicture(mug: mug, size: _picture),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          WholeName(
                            mug.localName,
                            joints: mug.nameJoints,
                            maxLines: 2,
                            style: text.bodyLarge,
                          ),
                          if (meta != null) Text(meta, style: text.bodySmall),
                          SuggestedPrice(
                            key: ValueKey('scan-price-${mug.id}'),
                            mug: mug,
                            style: text.bodySmall,
                          ),
                          if (extra.contains(mug.id))
                            Text(
                              Strings.scanSummaryCopy,
                              key: ValueKey('scan-copy-${mug.id}'),
                              style: text.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (copies > 1)
                      Text(Strings.copiesBadge(copies), style: text.bodyLarge),
                  ],
                ),
              ),
            );
          },
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
            child: PencilButton(
              key: const ValueKey('scan-summary-close'),
              onPressed: () => AppRoutes.back(context),
              label: Strings.scanSummaryClose,
            ),
          ),
        ),
      ],
    );
  }
}
