import 'package:flutter/widgets.dart';

import '../../../data/catalog_refresh.dart';
import '../../../strings.dart';
import '../../catalog_refresh_scope.dart';
import '../../pencil/pencil.dart';
import 'note_row.dart';

/// The "Mug catalog" row of Settings. A tap checks for a new catalog at once,
/// whatever the once-a-day limit says, and the row shows the result. Only this
/// row rebuilds while the check runs.
class CatalogRow extends StatelessWidget {
  const CatalogRow({super.key});

  @override
  Widget build(BuildContext context) {
    final refresh = CatalogRefreshScope.of(context);
    final state = refresh.state;
    return NoteRow(
      title: Strings.catalogTitle,
      state: switch (state.phase) {
        // The button says it.
        RefreshPhase.idle => null,
        RefreshPhase.running => Strings.catalogChecking,
        RefreshPhase.upToDate => Strings.catalogUpToDate,
        RefreshPhase.updated =>
          state.updated == null
              ? Strings.catalogUpdated
              : Strings.catalogUpdatedTo(state.updated!),
        RefreshPhase.failed => state.error ?? Strings.catalogLoadFailed,
      },
      actions: [
        PencilButton(
          key: const ValueKey('catalog-row-check'),
          label: state.phase == RefreshPhase.failed
              ? Strings.scanRetry
              : Strings.catalogCheck,
          primary: false,
          maxLines: 3,
          onPressed: state.phase == RefreshPhase.running
              ? null
              : refresh.checkNow,
        ),
      ],
    );
  }
}
