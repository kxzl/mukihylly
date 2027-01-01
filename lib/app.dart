// Flutter 3.50 deprecates this library in favour of the material_ui package.
// The issue allows no extra packages, so we keep the SDK import for now.
import 'dart:async';
import 'dart:io';
import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/backup_service.dart';
import 'data/backup_size.dart';
import 'data/backup_status.dart';
import 'data/folder_copy.dart';
import 'data/catalog_images.dart';
import 'data/catalog_refresh.dart';
import 'data/catalog_repository.dart';
import 'data/image_pack_repository.dart';
import 'data/phone_settings.dart';
import 'data/scene_pack_repository.dart';
import 'data/recognition_repository.dart';
import 'data/collection_store.dart';
import 'data/matcher_host.dart';
import 'l10n/l10n.dart';
import 'data/treat_store.dart';
import 'logic/mug_matcher.dart';
import 'logic/scene_pick.dart';
import 'models/app_settings.dart';
import 'strings.dart';
import 'theme/app_theme.dart';
import 'ui/backup_lifecycle.dart';
import 'ui/backup_scope.dart';
import 'ui/catalog_images_scope.dart';
import 'ui/catalog_refresh_scope.dart';
import 'ui/capture_scope.dart';
import 'ui/catalog_scope.dart';
import 'ui/collection_scope.dart';
import 'ui/motion/full_motion.dart';
import 'ui/image_pack_scope.dart';
import 'ui/scene_pack_scope.dart';
import 'ui/recognition_files_scope.dart';
import 'ui/recognition_scope.dart';
import 'ui/glyph_warm_up.dart';
import 'ui/book/paper_lift.dart';
import 'ui/routes.dart';
import 'ui/scene_scope.dart';
import 'ui/ui_scale.dart';
import 'ui/treat_scope.dart';
import 'ui/widgets/picture_rings.dart';

/// Root widget. Opens on the home screen; every screen is a named route from
/// [AppRoutes]. The caller starts the catalog load and loads [collection].
/// The theme and motion settings in [collection] apply to the whole app.
class MukihyllyApp extends StatefulWidget {
  const MukihyllyApp({
    super.key,
    required this.repository,
    required this.collection,
    this.refresh,
    this.imagePack,
    this.scenePack,
    this.recognitionFiles,
    this.images,
    this.random,
    this.backup,
    this.backupStatus,
    this.autoCopy,
    this.measureBackupSize,
    this.treat,
    this.capture,
    this.matcher,
    this.loadMatcher,
  });

  /// The catalog the screens read.
  final CatalogRepository repository;

  /// The owned mugs and the settings the screens read and change.
  final CollectionStore collection;

  /// The catalog refresh the Settings row and the image kill switch read. Null
  /// means one that fetches nothing.
  final CatalogRefresh? refresh;

  /// The image pack the Settings row and the pictures read. Null means one
  /// that downloads nothing.
  final ImagePackRepository? imagePack;

  /// The free scene pack the Settings row reads. Null means one that
  /// downloads nothing.
  final ScenePackRepository? scenePack;

  /// The quick scan model and vectors the Settings row reads. Null means one
  /// that downloads nothing.
  final RecognitionRepository? recognitionFiles;

  /// Where mug pictures come from. Null means the one built from the pack and
  /// the refresh.
  final CatalogImages? images;

  /// The random source of the "change each time" scene pick. Tests pass a
  /// seeded one; the app uses a fresh one.
  final Random? random;

  /// Writes and reads backup files. Tests pass one with fake share and picker
  /// functions; the app builds the real one for [collection].
  final BackupService? backup;

  /// What the app remembers about backups (the last file, the last copy, the
  /// changes since). Null means one that is not saved (tests).
  final BackupStatus? backupStatus;

  /// The automatic copy to a folder the user picked. Null means one with no
  /// folder picker (tests, iPhone for now): the Settings row is hidden.
  final AutoCopyService? autoCopy;

  /// Measures the size of the collection and photos for Settings. Null means
  /// the real measure of the documents folder.
  final Future<BackupSize> Function()? measureBackupSize;

  /// The everyone's treat and the rating request. The app passes one; without
  /// it (tests) nothing is unlocked or asked for by itself, and the Scenery
  /// screen still shows the progress.
  final TreatStore? treat;

  /// The camera, cutout and photo storage for "my photo". Null leaves the
  /// feature out (no button, no photo on the shelf): tests that do not need it
  /// pass nothing.
  final CaptureServices? capture;

  /// Recognises a mug from its cut-out, for quick scan. Null when no model and
  /// vectors are on the phone (and in tests): the feature is then absent.
  final MugMatcher? matcher;

  /// Makes a matcher for the quick scan files on the phone. The app calls it
  /// at start and whenever the files change. Used in place of [matcher].
  final Future<MugMatcher?> Function()? loadMatcher;

  @override
  State<MukihyllyApp> createState() => _MukihyllyAppState();
}

class _MukihyllyAppState extends State<MukihyllyApp>
    with WidgetsBindingObserver {
  late final SceneSession _scenes = SceneSession(random: widget.random);
  late final BackupService _backup =
      widget.backup ?? BackupService.fromConfig(widget.collection);
  late final BackupStatus _backupStatus = widget.backupStatus ?? BackupStatus();
  late final AutoCopyService _autoCopy =
      widget.autoCopy ??
      AutoCopyService(backup: _backup, status: _backupStatus);
  late final TreatStore _treat =
      widget.treat ?? TreatStore(collection: widget.collection);

  late final CatalogRefresh _refresh =
      widget.refresh ??
      CatalogRefresh(repository: widget.repository, manifestUrl: '');

  late final ImagePackRepository _pack =
      widget.imagePack ??
      ImagePackRepository(
        documents: () async => throw const FileSystemException('no folder'),
        refresh: _refresh,
      );

  late final ScenePackRepository _scenePack =
      widget.scenePack ??
      ScenePackRepository(
        documents: () async => throw const FileSystemException('no folder'),
        refresh: _refresh,
      );

  late final RecognitionRepository _recognition =
      widget.recognitionFiles ??
      RecognitionRepository(
        documents: () async => throw const FileSystemException('no folder'),
        refresh: _refresh,
      );

  late final CatalogImages _images =
      widget.images ?? CatalogImages(pack: _pack, refresh: _refresh);

  late final MatcherHost? _scanner = switch (widget.loadMatcher) {
    null => null,
    final load => MatcherHost(load: load, files: _recognition),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_scanner?.reload());
    _waitForList();
    // Counts the changes for the backup reminder.
    _backupStatus.watch(widget.collection);
    // Kept past a restart: the next start no longer finds a bad file.
    if (widget.collection.keptBadFile) _backupStatus.setUnreadNotice(true);
    // The treat and the rating request wait for the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.treat != null) unawaited(_treat.start());
    });
  }

  /// How long to wait before the app asks for the first list of mugs again,
  /// while it stays open without one. The last one repeats.
  static const List<Duration> _listRetries = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
  ];

  Timer? _listTimer;
  int _listTries = 0;

  /// Asks again later, quietly, if there is still no list of mugs. A timer,
  /// not a network listener: nothing runs once the list is there or while the
  /// app is not in front.
  void _waitForList() {
    _listTimer?.cancel();
    if (!_refresh.awaitingFirstCatalog) return;
    final wait = _listRetries[min(_listTries, _listRetries.length - 1)];
    _listTimer = Timer(wait, () async {
      _listTries++;
      await _refresh.checkIfNoCatalog(quiet: true);
      final app = WidgetsBinding.instance.lifecycleState;
      if (mounted && (app == null || app == AppLifecycleState.resumed)) {
        _waitForList();
      }
    });
  }

  /// Back in front with no list of mugs yet (the internet may be on now).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh.checkIfNoCatalog());
      _listTries = 0;
      _waitForList();
    } else {
      _listTimer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _listTimer?.cancel();
    unawaited(_scanner?.dispose());
    if (widget.backupStatus == null) _backupStatus.dispose();
    _treat.dispose();
    if (widget.images == null) _images.dispose();
    if (widget.refresh == null) _refresh.dispose();
    if (widget.imagePack == null) _pack.dispose();
    if (widget.scenePack == null) _scenePack.dispose();
    if (widget.recognitionFiles == null) _recognition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BackupLifecycle(
      store: widget.collection,
      status: _backupStatus,
      autoCopy: _autoCopy,
      child: CollectionScope(
        store: widget.collection,
        child: CaptureScope(
          services: widget.capture,
          child: RecognitionScope(
            matcher: widget.matcher,
            live: _scanner?.current,
            reload: _scanner?.reload,
            child: SceneScope(
              session: _scenes,
              child: TreatScope(
                store: _treat,
                child: CatalogScope(
                  repository: widget.repository,
                  child: BackupScope(
                    service: _backup,
                    status: _backupStatus,
                    autoCopy: _autoCopy,
                    measure: widget.measureBackupSize ?? BackupSize.measureApp,
                    child: CatalogRefreshScope(
                      refresh: _refresh,
                      child: ImagePackScope(
                        pack: _pack,
                        child: ScenePackScope(
                          pack: _scenePack,
                          child: RecognitionFilesScope(
                            files: _recognition,
                            child: CatalogImagesScope(
                              images: _images,
                              child: _AppShell(store: widget.collection),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The MaterialApp. It sits below the scopes so a settings change rebuilds it.
/// It also hands the Language setting to [L10n], which `Strings` reads.
class _AppShell extends StatefulWidget {
  const _AppShell({required this.store});

  /// The store the shell reads its settings from.
  final CollectionStore store;

  @override
  State<_AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<_AppShell> with WidgetsBindingObserver {
  String? _language;

  /// The settings the last build of the shell used. The shell rebuilds only
  /// when one of these changes, not on every mark: a rebuild of `MaterialApp`
  /// walks about a hundred framework elements and the whole page stack.
  _Look? _built;

  static _Look _lookOf(AppSettings s) => (
    theme: s.theme,
    motion: s.motion,
    clear: s.clear,
    size: s.uiSize,
    language: s.language,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_onCollection);
    phoneContrastText.addListener(_onPhoneContrast);
  }

  void _onPhoneContrast() => setState(() {});

  /// Back from the phone's settings: "High contrast text" may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(readPhoneContrastText());
  }

  /// The phone's language list changed while the app runs.
  @override
  void didChangeLocales(List<Locale>? locales) {
    final chosen = widget.store.value.settings.language;
    if (_languageFor(chosen) != _language) setState(() {});
  }

  static String _languageFor(String chosen) =>
      L10n.resolve(chosen, WidgetsBinding.instance.platformDispatcher.locales);

  @override
  void didUpdateWidget(_AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store, widget.store)) {
      oldWidget.store.removeListener(_onCollection);
      widget.store.addListener(_onCollection);
    }
  }

  void _onCollection() {
    if (_lookOf(widget.store.value.settings) != _built) setState(() {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_onCollection);
    phoneContrastText.removeListener(_onPhoneContrast);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Sets the language before any text is built, and when it changes after
  /// the first frame, rebuilds every widget: most of them read `Strings` and
  /// do not depend on anything that tells them the language changed.
  void _applyLanguage(String code) {
    L10n.setLanguage(_languageFor(code));
    final previous = _language;
    _language = L10n.language;
    if (previous != null && previous != _language) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
    }
  }

  void _rebuildAll() {
    if (!mounted) return;
    void visit(Element element) {
      element.markNeedsBuild();
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.store.value.settings;
    _built = _lookOf(settings);
    _applyLanguage(settings.language);
    final normal = settings.clear == ClearSetting.normal;
    final clear =
        settings.clear == ClearSetting.clear ||
        !normal && phoneContrastText.value;
    return MaterialApp(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const PaperLiftScrollBehavior(),
      theme: clear ? AppTheme.clearLight : AppTheme.light,
      darkTheme: clear ? AppTheme.clearDark : AppTheme.dark,
      // Used while the phone asks for high contrast.
      highContrastTheme: normal ? AppTheme.light : AppTheme.clearLight,
      highContrastDarkTheme: normal ? AppTheme.dark : AppTheme.clearDark,
      themeMode: switch (settings.theme) {
        ThemeSetting.system => ThemeMode.system,
        ThemeSetting.light => ThemeMode.light,
        ThemeSetting.dark => ThemeMode.dark,
      },
      locale: L10n.locale,
      supportedLocales: [for (final code in L10n.supported) Locale(code)],
      // The SDK texts of Material widgets (tooltips, dialogs, date pickers) in
      // the same languages. Deprecated with the library, like the import.
      localizationsDelegates: const [
        // ignore: deprecated_member_use
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => OutlineScrollWatch(
        child: GlyphWarmUp(
          // The size step wraps the motion fix, which reads the zoomed
          // MediaQuery.
          child: UiScaleZoom(
            size: settings.uiSize,
            child: Builder(
              builder: (context) => _EveningBars(
                child: _withMotion(context, settings.motion, child),
              ),
            ),
          ),
        ),
      ),
      initialRoute: AppRoutes.home,
      onGenerateInitialRoutes: AppRoutes.onGenerateInitialRoutes,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      onUnknownRoute: AppRoutes.onUnknownRoute,
    );
  }
}

/// Colours the status and navigation bar for the evening. The app has no
/// `AppBar` to do it. In light it does nothing until there has been an
/// evening to undo.
class _EveningBars extends StatefulWidget {
  const _EveningBars({required this.child});

  final Widget child;

  @override
  State<_EveningBars> createState() => _EveningBarsState();
}

class _EveningBarsState extends State<_EveningBars> {
  bool _wasEvening = false;

  @override
  Widget build(BuildContext context) {
    final evening = Theme.of(context).brightness == Brightness.dark;
    if (evening || _wasEvening) {
      _wasEvening = evening;
      SystemChrome.setSystemUIOverlayStyle(
        evening ? AppBars.evening : AppBars.day,
      );
    }
    return widget.child;
  }
}

/// The settings the app shell reads.
typedef _Look = ({
  ThemeSetting theme,
  MotionSetting motion,
  ClearSetting clear,
  UiSize size,
  String language,
});

/// Settles `MediaQuery.disableAnimations`, which `AppMotion.of` reads: true for
/// reduced, false for full, and for system true when the phone asks for less
/// motion. Android sets `disableAnimations`; iOS Reduce Motion sets only
/// `reduceMotion`, so system honours either flag.
Widget _withMotion(BuildContext context, MotionSetting motion, Widget? child) {
  // The framework's animation clocks do not read MediaQuery.
  FullMotion.force = motion == MotionSetting.full;
  if (child == null) return const SizedBox.shrink();
  final media = MediaQuery.of(context);
  final bool disable = switch (motion) {
    MotionSetting.system => media.disableAnimations || media.reduceMotion,
    MotionSetting.full => false,
    MotionSetting.reduced => true,
  };
  if (media.disableAnimations == disable) return child;
  return MediaQuery(
    data: media.copyWith(disableAnimations: disable),
    child: child,
  );
}
