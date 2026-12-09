// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/catalog_repository.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';

/// What a screen shows when the catalog is not there: the error, or a loading
/// line while the first read is running, on a kit card so it reads over a scene.
class CatalogPending extends StatelessWidget {
  const CatalogPending({super.key, required this.state});

  final CatalogState state;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: PencilCard(
          child: Text(
            state.error ?? Strings.loading,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
