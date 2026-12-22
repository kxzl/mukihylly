// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/catalog_refresh.dart';
import '../../data/catalog_repository.dart';
import '../../data/download_failure.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_refresh_scope.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../pencil/pencil.dart';

/// What a screen shows when the catalog is not there: the error with a button
/// to try again, or a loading line while the first read is running, printed
/// flat on the page. In a build with a catalog address it says that the list
/// of mugs needs the internet the first time.
class CatalogPending extends StatelessWidget {
  const CatalogPending({super.key, required this.state});

  final CatalogState state;

  void _retry(BuildContext context) {
    CatalogScope.repositoryOf(context).load();
    CatalogRefreshScope.readOf(context).checkNow();
  }

  @override
  Widget build(BuildContext context) {
    final refresh = CatalogRefreshScope.of(context);
    // The first list comes from the internet: say so, not "could not load".
    final first = refresh.awaitingFirstCatalog && state.error != null;
    final getting = first && refresh.state.phase == RefreshPhase.running;
    final message = switch (null) {
      _ when getting => Strings.firstListGetting,
      _ when !first => state.error ?? Strings.loading,
      _ when refresh.state.error == Strings.catalogNeedsNewApp =>
        Strings.catalogNeedsNewApp,
      _ when refresh.state.failure == DownloadFailure.noSpace =>
        Strings.scanNoSpace,
      _ => Strings.firstListNeedsInternet,
    };
    // Marks from a saved copy (or from before) do not show without the list.
    final marked = first && CollectionScope.of(context).entries.isNotEmpty;
    final style = pencilLabelStyle(
      context,
      AppTextSizes.body,
      context.pencil.colors.ink,
      weight: AppFontWeights.body,
    ).copyWith(height: 1.4);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.m,
          children: [
            Semantics(
              liveRegion: first,
              child: Text(message, textAlign: TextAlign.center, style: style),
            ),
            if (marked)
              Text(
                Strings.firstListMarksKept,
                textAlign: TextAlign.center,
                style: style,
              ),
            if (state.error != null && !getting)
              PencilButton(
                key: const ValueKey('catalog-retry'),
                label: Strings.scanRetry,
                onPressed: () => _retry(context),
              ),
          ],
        ),
      ),
    );
  }
}
