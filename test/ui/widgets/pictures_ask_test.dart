// The question about the mug pictures, the offers after it and the camera
// button. Real fonts, for the checks of the layout.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/backup_status.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/download_failure.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/scanner_page.dart';
import 'package:mukihylly/ui/widgets/download_block.dart';
import 'package:mukihylly/ui/widgets/pictures_ask.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';

final String _hash = 'cd' * 32;

Manifest _manifest({bool enabled = true}) => Manifest(
  version: 1,
  imagesEnabled: enabled,
  catalog: ManifestFile(url: 'c.json', sha256: _hash),
  images: ManifestFile(
    url: 'images.pack',
    sha256: _hash,
    bytes: 6300000,
    version: 1,
  ),
);

class _Refresh extends CatalogRefresh {
  _Refresh(this.held) : super(repository: fakeRepository(), manifestUrl: '');

  Manifest? held;

  @override
  Manifest? get manifest => held;

  @override
  bool get imagesEnabled =>
      AppConfig.catalogPictures && (held?.imagesEnabled ?? true);

  void arrive(Manifest next) {
    held = next;
    notifyListeners();
  }
}

class _Pack extends ImagePackRepository {
  _Pack(CatalogRefresh refresh)
    : super(
        documents: () async => throw StateError('no disk'),
        refresh: refresh,
      );

  bool reading = false;
  int downloads = 0;

  @override
  bool get restoring => reading;

  @override
  Future<void> download() async {
    downloads++;
    value = const ImagePackState(
      downloading: true,
      received: 3150000,
      total: 6300000,
    );
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

final _question = _key('ask-pictures-get');

void main() {
  setUpAll(loadBundledFonts);
  setUp(() => PicturesAskHost.enabled = true);
  tearDown(() {
    PicturesAskHost.enabled = null;
    AppConfig.debugCatalogPictures = null;
    L10n.setLanguage('en');
  });

  late _Refresh refresh;
  late _Pack pack;
  late CollectionStore store;

  Map<String, CollectionEntry> owned(int count) => {
    for (final mug in sampleCatalog().mugs.take(count))
      mug.id: CollectionEntry(mark: Mark.owned, added: DateTime(2026, 12, 1)),
  };

  Future<void> pump(
    WidgetTester tester, {
    AppSettings settings = const AppSettings(language: 'en'),
    int mugs = 0,
    Manifest? held,
    bool offline = false,
    ImagePackState state = const ImagePackState(),
    bool reading = false,
    BackupStatus? backupStatus,
  }) async {
    refresh = _Refresh(offline ? null : held ?? _manifest());
    pack = _Pack(refresh)
      ..value = state
      ..reading = reading;
    store = fakeCollection(settings: settings, entries: owned(mugs));
    addTearDown(pack.dispose);
    addTearDown(refresh.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        key: UniqueKey(),
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
        refresh: refresh,
        imagePack: pack,
        backupStatus: backupStatus,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> wait(WidgetTester tester) async {
    await tester.pump(PicturesAskHost.delay);
    await tester.pumpAndSettle();
  }

  testWidgets('asked once, with the size; not before the first frame', (
    tester,
  ) async {
    await pump(tester);
    expect(_question, findsNothing);
    await wait(tester);
    expect(
      find.text(Strings.picturesGetShort(Strings.fileSize(6300000))),
      findsWidgets,
    );
    expect(find.text(Strings.picturesAskBody), findsOneWidget);
    expect(store.value.settings.picturesAsked, isTrue);

    // A later start with what was saved.
    await tester.pumpWidget(const SizedBox());
    await pump(
      tester,
      settings: AppSettings.fromJson(store.value.settings.toJson()),
    );
    await wait(tester);
    expect(_question, findsNothing);
  });

  testWidgets('"Not now", Back and a tap outside keep the offers', (
    tester,
  ) async {
    final ways = <Future<void> Function()>[
      () => tester.tap(_key('ask-pictures-no')),
      () => tester.binding.handlePopRoute(),
      () => tester.tapAt(const Offset(4, 4)),
    ];
    for (final way in ways) {
      await tester.pumpWidget(const SizedBox());
      await pump(tester);
      await wait(tester);
      expect(_question, findsOneWidget);
      await way();
      await tester.pumpAndSettle();
      expect(_question, findsNothing);
      expect(pack.downloads, 0);
      expect(store.value.settings.picturesOfferDismissed, isFalse);
      expect(_key('shelf-pictures-get'), findsOneWidget);
      await tester.tap(find.text(Strings.tabMissing));
      await tester.pumpAndSettle();
      expect(_key('missing-pictures-get'), findsOneWidget);
    }
  });

  testWidgets('"No thanks" removes the offers of Home for good', (
    tester,
  ) async {
    await pump(
      tester,
      settings: const AppSettings(language: 'en', picturesAsked: true),
    );
    await tester.ensureVisible(_key('shelf-pictures-no'));
    await tester.pumpAndSettle();
    await tester.tap(_key('shelf-pictures-no'));
    await tester.pumpAndSettle();
    expect(store.value.settings.picturesOfferDismissed, isTrue);
    expect(_key('shelf-pictures-get'), findsNothing);
    await tester.tap(find.text(Strings.tabMissing));
    await tester.pumpAndSettle();
    expect(_key('missing-pictures-get'), findsNothing);
  });

  testWidgets('Get downloads and the page shows how it goes', (tester) async {
    await pump(tester, mugs: 2);
    await wait(tester);
    await tester.tap(_question);
    await tester.pumpAndSettle();
    expect(pack.downloads, 1);
    expect(find.byType(DownloadStrip), findsOneWidget);
    pack.value = const ImagePackState(
      failure: DownloadFailure.offline,
      error: 'x',
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanOffline), findsOneWidget);
    await tester.ensureVisible(_key('shelf-pictures-get'));
    await tester.pumpAndSettle();
    await tester.tap(_key('shelf-pictures-get'));
    await tester.pump();
    pack.value = const ImagePackState(installedVersion: 1);
    await tester.pumpAndSettle();
    expect(find.text(Strings.picturesHere), findsOneWidget);
  });

  testWidgets('not asked: build without pictures', (tester) async {
    AppConfig.debugCatalogPictures = false;
    await pump(tester);
    await wait(tester);
    expect(_question, findsNothing);
    expect(store.value.settings.picturesAsked, isFalse);
  });

  for (final (name, held, state, reading, settings) in [
    (
      'switched off',
      _manifest(enabled: false),
      const ImagePackState(),
      false,
      const AppSettings(),
    ),
    (
      'restoring',
      _manifest(),
      const ImagePackState(),
      true,
      const AppSettings(),
    ),
    (
      'installed',
      _manifest(),
      const ImagePackState(installedVersion: 1),
      false,
      const AppSettings(),
    ),
    (
      'downloading',
      _manifest(),
      const ImagePackState(downloading: true),
      false,
      const AppSettings(),
    ),
    (
      'No thanks said',
      _manifest(),
      const ImagePackState(),
      false,
      const AppSettings(picturesOfferDismissed: true),
    ),
    (
      'asked before',
      _manifest(),
      const ImagePackState(),
      false,
      const AppSettings(picturesAsked: true),
    ),
  ]) {
    testWidgets('not asked: $name', (tester) async {
      await pump(
        tester,
        held: held,
        state: state,
        reading: reading,
        settings: settings,
      );
      await wait(tester);
      expect(_question, findsNothing);
      expect(store.value.settings.picturesAsked, settings.picturesAsked);
    });
  }

  testWidgets('offline: not asked; asked when the size is known', (
    tester,
  ) async {
    await pump(tester, offline: true);
    await wait(tester);
    expect(_question, findsNothing);
    expect(store.value.settings.picturesAsked, isFalse);
    refresh.arrive(_manifest());
    await tester.pump();
    await wait(tester);
    expect(_question, findsOneWidget);
  });

  testWidgets('waits for a dialog, a slip and the Overview', (tester) async {
    await pump(tester, offline: true, mugs: 1);
    // A dialog.
    await tester.tap(find.text(Strings.addLabel));
    await tester.pumpAndSettle();
    refresh.arrive(_manifest());
    await tester.pump();
    await wait(tester);
    expect(_question, findsNothing);
    await tester.tap(find.text(Strings.dialogCancel));
    await tester.pumpAndSettle();
    // A slip.
    StickyNoteToast.show(
      tester.element(find.text(Strings.tabMissing)),
      message: 'A slip',
      hold: const Duration(seconds: 4),
    );
    await wait(tester);
    expect(_question, findsNothing);
    // The Overview, until the slip has gone.
    await tester.tap(find.text(Strings.navOverview));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(_question, findsNothing);
    await tester.tap(find.text(Strings.tabShelf).last);
    await tester.pumpAndSettle();
    await wait(tester);
    expect(_question, findsOneWidget);
  });

  testWidgets('the backup note waits for the question', (tester) async {
    final status = BackupStatus();
    addTearDown(status.dispose);
    await status.load();
    await pump(tester, mugs: 10, backupStatus: status);
    await wait(tester);
    final note = find.text(Strings.remindNever(10, wanted: 0));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(note, findsNothing);
    await tester.tap(_key('ask-pictures-no'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(note, findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
  });

  test('settings saved before the question still load', () {
    final old = const AppSettings(picturesOfferDismissed: true).toJson();
    expect(old.containsKey('picturesAsked'), isFalse);
    expect(AppSettings.fromJson(old).picturesAsked, isFalse);
    const asked = AppSettings(picturesAsked: true);
    expect(AppSettings.fromJson(asked.toJson()), asked);
    expect(asked, isNot(const AppSettings()));
  });

  testWidgets('Camera on the shelf opens what the camera needs', (
    tester,
  ) async {
    await pump(
      tester,
      mugs: 2,
      settings: const AppSettings(language: 'en', picturesAsked: true),
    );
    expect(_key('shelf-add'), findsNothing);
    expect(find.text(Strings.scanSign), findsOneWidget);
    await tester.tap(_key('shelf-camera'));
    await tester.pumpAndSettle();
    expect(find.byType(ScannerPage), findsOneWidget);
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('360x640, Extra large: nothing overflows in $language', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final mugs in [0, 3]) {
        await tester.pumpWidget(const SizedBox());
        await pump(
          tester,
          mugs: mugs,
          settings: AppSettings(language: language, uiSize: UiSize.extraLarge),
        );
        await wait(tester);
        // The question, then the shelf under it, then Missing.
        expect(_question, findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(_key('ask-pictures-no'));
        await tester.pumpAndSettle();
        await tester.tap(_key('ask-pictures-no'));
        await tester.pumpAndSettle();
        expect(_key('shelf-pictures-get'), findsOneWidget);
        await tester.ensureVisible(_key('shelf-pictures-get'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushReplacementNamed(AppRoutes.missing);
        await tester.pumpAndSettle();
        expect(_key('missing-pictures-get'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
