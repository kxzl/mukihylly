// Flutter 3.50 deprecates this library in favour of the material_ui package.
// The issue allows no extra packages, so we keep the SDK import for now.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'data/catalog_repository.dart';
import 'strings.dart';
import 'theme/app_theme.dart';
import 'ui/catalog_scope.dart';
import 'ui/routes.dart';

/// Root widget. Opens on the home screen; every screen is a named route from
/// [AppRoutes]. The caller starts the catalog load.
class MukihyllyApp extends StatelessWidget {
  const MukihyllyApp({super.key, required this.repository});

  /// The catalog the screens read.
  final CatalogRepository repository;

  @override
  Widget build(BuildContext context) {
    return CatalogScope(
      repository: repository,
      child: MaterialApp(
        title: Strings.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        initialRoute: AppRoutes.home,
        onGenerateInitialRoutes: AppRoutes.onGenerateInitialRoutes,
        onGenerateRoute: AppRoutes.onGenerateRoute,
        onUnknownRoute: AppRoutes.onUnknownRoute,
      ),
    );
  }
}
