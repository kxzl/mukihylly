// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/catalog_repository.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_refresh_scope.dart';
import '../catalog_scope.dart';
import '../pencil/pencil.dart';

/// What a screen shows when the catalog is not there: the error with a button
/// to try again, or a loading line while the first read is running, printed
/// flat on the page.
class CatalogPending extends StatelessWidget {
  const CatalogPending({super.key, required this.state});

  final CatalogState state;

  void _retry(BuildContext context) {
    CatalogScope.repositoryOf(context).load();
    CatalogRefreshScope.readOf(context).checkNow();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.m,
          children: [
            Text(
              state.error ?? Strings.loading,
              textAlign: TextAlign.center,
              style: pencilLabelStyle(
                context,
                AppTextSizes.body,
                context.pencil.colors.ink,
                weight: AppFontWeights.body,
              ).copyWith(height: 1.4),
            ),
            if (state.error != null)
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
