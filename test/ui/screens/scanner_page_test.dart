import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/download_failure.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/data/recognition_repository.dart';
import 'package:mukihylly/data/recognition_state.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';
import 'package:mukihylly/ui/screens/scan_screen.dart';
import 'package:mukihylly/ui/screens/scanner_page.dart';

import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fake_segmenter.dart';

const String _hash =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

ManifestFile _file(int bytes, {int? version}) =>
    ManifestFile(url: 'f', sha256: _hash, bytes: bytes, version: version);

final Manifest _manifest = Manifest(
  version: 1,
  catalog: _file(10),
  model: _file(23000000),
  vectors: _file(2000000),
  images: _file(60000000, version: 1),
);

/// A catalog refresh with a manifest, or without one when offline.
class FakeRefresh extends CatalogRefresh {
  FakeRefresh(CatalogRepository repository)
    : super(repository: repository, manifestUrl: '');

  Manifest? held = _manifest;
  int checks = 0;

  /// What broke the last check.
  DownloadFailure? failure = DownloadFailure.offline;

  /// What the last check told the user.
  String? error;

  /// Holds a check open until the test completes it.
  Completer<void>? hold;

  @override
  Manifest? get manifest => held;

  @override
  RefreshState get state =>
      RefreshState(RefreshPhase.failed, error: error, failure: failure);

  @override
  Future<RefreshState> checkNow() async {
    checks++;
    await hold?.future;
    return state;
  }
}

/// Scan files that arrive when the test says so.
class FakeFiles extends RecognitionRepository {
  FakeFiles(CatalogRefresh refresh)
    : super(documents: () async => Directory.systemTemp, refresh: refresh);

  Completer<DownloadFailure?>? running;
  int downloads = 0;
  int removes = 0;

  @override
  Future<void> download() async {
    if (running != null) return running!.future.then((_) {});
    if (value.installed) return;
    downloads++;
    running = Completer();
    value = const RecognitionState(downloading: true, total: 100, received: 45);
    final failure = await running!.future;
    running = null;
    value = failure == null && !_cancelled
        ? const RecognitionState(hasModel: true, hasVectors: true)
        : RecognitionState(failure: failure);
    _cancelled = false;
  }

  bool _cancelled = false;

  @override
  void cancel() {
    _cancelled = true;
    running?.complete(null);
  }

  @override
  Future<void> remove() async {
    removes++;
    value = const RecognitionState();
  }

  /// Moves the running download to [percent].
  void move(int percent) => value = RecognitionState(
    downloading: true,
    total: 100,
    received: percent,
  );

  /// Ends the running download.
  void finish([DownloadFailure? failure]) => running!.complete(failure);
}

class FakePictures extends ImagePackRepository {
  FakePictures(CatalogRefresh refresh)
    : super(documents: () async => Directory.systemTemp, refresh: refresh);

  int downloads = 0;

  @override
  Future<void> download() async {
    downloads++;
    value = const ImagePackState(downloading: true, total: 100, received: 30);
  }

  @override
  void cancel() => value = const ImagePackState();
}

/// The cut-out of a phone without Google Play services.
class _NoGoogle extends FakeSegmenter implements CheckableSegmenter {
  @override
  Future<SegmenterState> check() async => SegmenterState.unavailable;
}

class FakeScanner implements MugMatcher {
  @override
  Future<MatchResult> match(Uint8List cutout) async =>
      const MatchResult(top: [], autoAdd: false);

  @override
  Future<void> dispose() async {}
}

class Rig {
  late final FakeRefresh refresh;
  late final FakeFiles files;
  late final FakePictures pictures;
  final FakeCameraGateway camera = FakeCameraGateway();

  /// True makes files that are on the phone give no scanner.
  bool broken = false;
}

Future<Rig> pump(
  WidgetTester tester, {
  void Function(Rig)? before,
  Size size = const Size(822, 1828),
  FakeSegmenter? segmenter,
}) async {
  final rig = Rig();
  final repository = fakeRepository(catalog: sampleCatalog());
  rig.refresh = FakeRefresh(repository);
  rig.files = FakeFiles(rig.refresh);
  rig.pictures = FakePictures(rig.refresh);
  before?.call(rig);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: repository,
      collection: fakeCollection(),
      refresh: rig.refresh,
      recognitionFiles: rig.files,
      imagePack: rig.pictures,
      capture: CaptureServices(
        photos: PhotoStore(Directory.systemTemp),
        pipeline: FakePipeline(segmenter: segmenter),
        camera: () => rig.camera,
      ),
      loadMatcher: () async =>
          rig.files.value.installed && !rig.broken ? FakeScanner() : null,
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('empty-camera')));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('empty-camera')));
  await tester.pumpAndSettle();
  return rig;
}

final Finder get = find.byKey(const ValueKey('scanner-get'));
final Finder stop = find.byKey(const ValueKey('scanner-stop'));
final Finder byName = find.byKey(const ValueKey('scanner-find'));
final Finder getPictures = find.byKey(const ValueKey('pictures-get'));

void main() {
  // About the pictures: the build that has them, whatever the define says.
  setUp(() => AppConfig.debugCatalogPictures = true);
  tearDown(() => AppConfig.debugCatalogPictures = null);

  Future<void> tap(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('says why, how big and once; nothing downloads without a '
      'tap', (tester) async {
    final rig = await pump(tester);
    expect(find.byType(ScannerPage), findsOneWidget);
    expect(find.text(Strings.scanGetTitle), findsOneWidget);
    expect(find.text(Strings.scanGetBody('25 MB')), findsOneWidget);
    expect(
      find.text(Strings.picturesOfferBody('60.0 MB', '85.0 MB')),
      findsOneWidget,
    );
    expect(rig.files.downloads, 0);
    expect(rig.pictures.downloads, 0);
  });

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  /// Find with a search that matches nothing, so it offers the camera.
  Future<void> noMatchOnFind(WidgetTester tester) async {
    await tap(tester, byName);
    await tester.enterText(find.byType(EditableText), 'zzzzzz');
    await tester.pumpAndSettle();
  }

  final findCamera = find.byKey(const ValueKey('find-camera'));
  final anyFind = find.byType(FindScreen, skipOffstage: false);

  testWidgets('"Find by name" takes this page\'s place with Find, and Back '
      'returns to the shelf', (tester) async {
    await pump(tester);
    await tap(tester, byName);
    expect(find.byType(FindScreen), findsOneWidget);
    expect(find.byType(ScannerPage, skipOffstage: false), findsNothing);
    await back(tester);
    expect(anyFind, findsNothing);
    expect(find.byKey(const ValueKey('empty-camera')), findsOneWidget);
  });

  testWidgets('from Find the camera opens this page before the download, and '
      '"Find by name" goes back to the same Find', (tester) async {
    await pump(tester);
    await noMatchOnFind(tester);
    await tap(tester, findCamera);
    expect(find.byType(ScannerPage), findsOneWidget);
    await tap(tester, byName);
    expect(anyFind, findsOneWidget);
    expect(find.text('zzzzzz'), findsOneWidget);
    await back(tester);
    expect(anyFind, findsNothing);
    expect(find.byKey(const ValueKey('empty-camera')), findsOneWidget);
  });

  testWidgets('from Find, the camera that arrives goes back to Find', (
    tester,
  ) async {
    final rig = await pump(tester);
    await noMatchOnFind(tester);
    await tap(tester, findCamera);
    await tap(tester, get);
    rig.files.finish();
    await tester.pumpAndSettle();
    expect(find.byType(ScanScreen), findsOneWidget);
    await back(tester);
    expect(find.byType(FindScreen), findsOneWidget);
  });

  testWidgets('a manifest that needs a newer app says to update, not to try '
      'again later', (tester) async {
    final rig = await pump(
      tester,
      before: (rig) => rig.refresh
        ..held = null
        ..failure = null
        ..error = Strings.catalogNeedsNewApp,
    );
    await tap(tester, get);
    expect(find.text(Strings.scanNeedsNewApp), findsOneWidget);
    expect(find.text(Strings.catalogNeedsNewApp), findsNothing);
    expect(find.text(Strings.scanFailed), findsNothing);
    expect(rig.files.downloads, 0);
  });

  testWidgets('a phone without Google, with no camera files and no pictures: '
      'both are offered here, and then the camera works', (tester) async {
    final rig = await pump(tester, segmenter: _NoGoogle());
    expect(get, findsOneWidget);
    expect(getPictures, findsOneWidget);
    expect(byName, findsOneWidget);
    await tap(tester, get);
    rig.files.finish();
    await tester.pumpAndSettle();
    expect(find.byType(ScanScreen), findsOneWidget);
    expect(find.text(Strings.scanHintFill), findsOneWidget);
    expect(find.byKey(const ValueKey('scan-find')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('progress, then the camera opens by itself', (tester) async {
    final rig = await pump(tester);
    await tap(tester, get);
    expect(find.text(Strings.scanGetting(45)), findsOneWidget);
    expect(stop, findsOneWidget);
    expect(byName, findsOneWidget);

    rig.files.finish();
    await tester.pumpAndSettle();
    expect(find.byType(ScanScreen), findsOneWidget);
    expect(find.byType(ScannerPage), findsNothing);
  });

  testWidgets('cancel goes back to the offer', (tester) async {
    final rig = await pump(tester);
    await tap(tester, get);
    await tap(tester, stop);
    expect(find.text(Strings.scanGet), findsOneWidget);
    expect(find.byType(ScanScreen), findsNothing);
    expect(rig.files.downloads, 1);
  });

  testWidgets('offline and a full phone are said kindly, with Try again', (
    tester,
  ) async {
    final rig = await pump(tester);
    await tap(tester, get);
    rig.files.finish(DownloadFailure.offline);
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanOffline), findsOneWidget);
    expect(find.text(Strings.scanRetry), findsOneWidget);

    await tap(tester, get);
    rig.files.finish(DownloadFailure.noSpace);
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanNoSpace), findsOneWidget);
    expect(byName, findsOneWidget);
  });

  testWidgets('no manifest and no internet: it says so and downloads '
      'nothing', (tester) async {
    final rig = await pump(tester, before: (r) => r.refresh.held = null);
    await tap(tester, get);
    expect(find.text(Strings.scanOffline), findsOneWidget);
    expect(rig.files.downloads, 0);
  });

  testWidgets('leaving the page does not stop the download, and the camera '
      'does not jump up', (tester) async {
    final rig = await pump(tester);
    await tap(tester, get);
    await tap(tester, byName);
    expect(find.byType(ScannerPage), findsNothing);
    rig.files.finish();
    await tester.pumpAndSettle();
    expect(find.byType(ScanScreen), findsNothing);
    expect(rig.files.value.installed, isTrue);
  });

  testWidgets('coming back while it runs shows the progress and then the '
      'camera', (tester) async {
    final rig = await pump(tester);
    await tap(tester, get);
    Navigator.of(tester.element(find.byType(ScannerPage))).pop();
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('empty-camera')));
    expect(find.text(Strings.scanGetting(45)), findsOneWidget);
    rig.files.finish();
    await tester.pumpAndSettle();
    expect(find.byType(ScanScreen), findsOneWidget);
    expect(rig.files.downloads, 1);
  });

  testWidgets('files that are there but make no scanner are got again', (
    tester,
  ) async {
    final rig = await pump(
      tester,
      before: (r) {
        r.broken = true;
        r.files.value = const RecognitionState(
          hasModel: true,
          hasVectors: true,
        );
      },
    );
    await tap(tester, get);
    expect(rig.files.removes, 1);
    rig.broken = false;
    rig.files.finish();
    await tester.pumpAndSettle();
    expect(find.byType(ScanScreen), findsOneWidget);
  });

  testWidgets('a build with no catalog pictures offers none', (tester) async {
    AppConfig.debugCatalogPictures = false;
    addTearDown(() => AppConfig.debugCatalogPictures = null);
    final rig = await pump(tester);

    expect(get, findsOneWidget);
    expect(getPictures, findsNothing);
    expect(find.text(Strings.picturesOfferTitle), findsNothing);
    expect(rig.pictures.downloads, 0);
  });

  testWidgets('the pictures are got on their own tap', (tester) async {
    final rig = await pump(tester);
    await tap(tester, getPictures);
    expect(rig.pictures.downloads, 1);
    expect(rig.files.downloads, 0);
    expect(find.text(Strings.picturesDownloading(30)), findsOneWidget);
    rig.pictures.value = const ImagePackState(installedVersion: 1);
    await tester.pumpAndSettle();
    expect(find.text(Strings.picturesHere), findsOneWidget);
  });

  testWidgets('Cancel while the manifest is asked shows the offer at once, '
      'and a late failure says nothing', (tester) async {
    final rig = await pump(tester, before: (r) => r.refresh.held = null);
    rig.refresh.hold = Completer();
    await tap(tester, get);
    await tap(tester, stop);
    expect(find.text(Strings.scanGet), findsOneWidget);
    expect(stop, findsNothing);

    rig.refresh.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanOffline), findsNothing);
    expect(find.text(Strings.scanGet), findsOneWidget);
    expect(rig.files.downloads, 0);
  });

  testWidgets('a new tap during a cancelled check starts cleanly', (
    tester,
  ) async {
    final rig = await pump(tester, before: (r) => r.refresh.held = null);
    rig.refresh.hold = Completer();
    await tap(tester, get);
    await tap(tester, stop);
    await tap(tester, get);
    expect(stop, findsOneWidget);
    rig.refresh.held = _manifest;
    rig.refresh.hold!.complete();
    await tester.pumpAndSettle();
    expect(rig.files.downloads, 1);
    expect(stop, findsOneWidget);
  });

  testWidgets('Try again after a server error asks for a new manifest, after '
      'no internet it does not', (tester) async {
    final rig = await pump(tester);
    await tap(tester, get);
    rig.files.finish(DownloadFailure.offline);
    await tester.pumpAndSettle();
    await tap(tester, get);
    expect(rig.refresh.checks, 0);
    rig.files.finish(DownloadFailure.other);
    await tester.pumpAndSettle();
    await tap(tester, get);
    expect(rig.refresh.checks, 1);
    expect(rig.files.downloads, 3);
  });

  testWidgets('no manifest for another reason than the connection does not '
      'say no internet', (tester) async {
    await pump(
      tester,
      before: (r) {
        r.refresh.held = null;
        r.refresh.failure = DownloadFailure.other;
      },
    );
    await tap(tester, get);
    expect(find.text(Strings.scanFailed), findsOneWidget);
    expect(find.text(Strings.scanOffline), findsNothing);
  });

  testWidgets('a screen reader hears the progress a few times, not every '
      'percent', (tester) async {
    final semantics = tester.ensureSemantics();
    final rig = await pump(tester);
    await tap(tester, get);
    final live = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.liveRegion == true,
    );
    final said = <String>{};
    for (var percent = 0; percent <= 100; percent++) {
      rig.files.move(percent);
      await tester.pump();
      said.add(tester.getSemantics(live).label);
    }
    expect(said, {
      for (final p in [0, 25, 50, 75]) Strings.scanGetting(p),
    });
    semantics.dispose();
  });

  testWidgets('the arrival of the pictures is told to a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final rig = await pump(tester);
    await tap(tester, getPictures);
    rig.pictures.value = const ImagePackState(installedVersion: 1);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text(Strings.picturesHere)),
      isSemantics(isLiveRegion: true),
    );
    semantics.dispose();
  });

  testWidgets('ready while away: no "must learn first", and Back from the '
      'camera does not return here', (tester) async {
    final rig = await pump(tester);
    await tap(tester, get);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    rig.files.finish();
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanReady), findsOneWidget);
    expect(find.text(Strings.scanGetTitle), findsNothing);
    expect(find.text(Strings.scanGetBody('25 MB')), findsNothing);

    await tap(tester, get);
    expect(find.byType(ScanScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(ScanScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(ScannerPage), findsNothing);
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    testWidgets('fits a small phone at twice the text size ($language)', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = [Locale(language)];
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final rig = await pump(tester, size: const Size(720, 1280));
      // The list is lazy: what is far below is not built until scrolled to.
      Future<void> show(Finder finder) async {
        // From the top: the scroll only goes down.
        tester
            .state<ScrollableState>(find.byType(Scrollable).last)
            .position
            .jumpTo(0);
        await tester.pump();
        await tester.scrollUntilVisible(
          finder,
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(finder, findsOneWidget);
      }

      await show(get);
      await tap(tester, get);
      await show(stop);
      rig.files.finish(DownloadFailure.offline);
      await tester.pumpAndSettle();
      await show(get);
      await show(getPictures);
      expect(tester.takeException(), isNull);
    });
  }
}
