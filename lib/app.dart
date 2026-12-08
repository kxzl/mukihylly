// Flutter 3.50 deprecates this library in favour of the material_ui package.
// The issue allows no extra packages, so we keep the SDK import for now.
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'data/catalog_repository.dart';
import 'data/collection_store.dart';
import 'logic/scene_pick.dart';
import 'models/app_settings.dart';
import 'strings.dart';
import 'theme/app_theme.dart';
import 'ui/catalog_scope.dart';
import 'ui/collection_scope.dart';
import 'ui/flush_on_pause.dart';
import 'ui/routes.dart';
import 'ui/scene_scope.dart';

/// Root widget. Opens on the home screen; every screen is a named route from
/// [AppRoutes]. The caller starts the catalog load and loads [collection].
/// The theme and motion settings in [collection] apply to the whole app.
class MukihyllyApp extends StatefulWidget {
  const MukihyllyApp({
    super.key,
    required this.repository,
    required this.collection,
    this.random,
  });

  /// The catalog the screens read.
  final CatalogRepository repository;

  /// The owned mugs and the settings the screens read and change.
  final CollectionStore collection;

  /// The random source of the "change each time" scene pick. Tests pass a
  /// seeded one; the app uses a fresh one.
  final Random? random;

  @override
  State<MukihyllyApp> createState() => _MukihyllyAppState();
}

class _MukihyllyAppState extends State<MukihyllyApp> {
  late final SceneSession _scenes = SceneSession(random: widget.random);

  @override
  Widget build(BuildContext context) {
    return FlushOnPause(
      store: widget.collection,
      child: CollectionScope(
        store: widget.collection,
        child: SceneScope(
          session: _scenes,
          child: CatalogScope(
            repository: widget.repository,
            child: const _AppShell(),
          ),
        ),
      ),
    );
  }
}

/// The MaterialApp. It sits below the scopes so a settings change rebuilds it.
class _AppShell extends StatelessWidget {
  const _AppShell();

  @override
  Widget build(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    return MaterialApp(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: switch (settings.theme) {
        ThemeSetting.system => ThemeMode.system,
        ThemeSetting.light => ThemeMode.light,
        ThemeSetting.dark => ThemeMode.dark,
      },
      builder: (context, child) => _withMotion(context, settings.motion, child),
      initialRoute: AppRoutes.home,
      onGenerateInitialRoutes: AppRoutes.onGenerateInitialRoutes,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      onUnknownRoute: AppRoutes.onUnknownRoute,
    );
  }
}

/// Settles `MediaQuery.disableAnimations`, which `AppMotion.of` reads: true for
/// reduced, false for full, and the phone's own choice for system.
Widget _withMotion(BuildContext context, MotionSetting motion, Widget? child) {
  final bool? force = switch (motion) {
    MotionSetting.system => null,
    MotionSetting.full => false,
    MotionSetting.reduced => true,
  };
  if (force == null || child == null) return child ?? const SizedBox.shrink();
  final media = MediaQuery.of(context);
  if (media.disableAnimations == force) return child;
  return MediaQuery(
    data: media.copyWith(disableAnimations: force),
    child: child,
  );
}
