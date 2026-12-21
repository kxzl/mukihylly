import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';
import 'package:mukihylly/data/download_failure.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/data/recognition_repository.dart';
import 'package:mukihylly/data/recognition_state.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/book/book.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/screens/home_screen.dart';
import 'package:mukihylly/ui/screens/scan_screen.dart';
import 'package:mukihylly/ui/screens/scanner_page.dart';

import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';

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

  @override
  Manifest? get manifest => held;

  @override
  RefreshState get state => const RefreshState(RefreshPhase.failed);

  @override
  Future<RefreshState> checkNow() async {
    checks++;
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

Future<Rig> pump(WidgetTester tester, {void Function(Rig)? before}) async {
  final rig = Rig();
  final repository = fakeRepository(catalog: sampleCatalog());
  rig.refresh = FakeRefresh(repository);
  rig.files = FakeFiles(rig.refresh);
  rig.pictures = FakePictures(rig.refresh);
  before?.call(rig);
  tester.view
    ..physicalSize = const Size(822, 1828)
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
        pipeline: FakePipeline(),
        camera: () => rig.camera,
      ),
      loadMatcher: () async =>
          rig.files.value.installed && !rig.broken ? FakeScanner() : null,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('empty-camera')));
  await tester.pumpAndSettle();
  return rig;
}

final Finder get = find.byKey(const ValueKey('scanner-get'));
final Finder stop = find.byKey(const ValueKey('scanner-stop'));
final Finder byName = find.byKey(const ValueKey('scanner-find'));
final Finder getPictures = find.byKey(const ValueKey('pictures-get'));

void main() {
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
      find.text(Strings.picturesOfferBody('60 MB', '85 MB')),
      findsOneWidget,
    );
    expect(rig.files.downloads, 0);
    expect(rig.pictures.downloads, 0);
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

  testWidgets('the pictures are got on their own tap', (tester) async {
    final rig = await pump(tester);
    await tap(tester, getPictures);
    expect(rig.pictures.downloads, 1);
    expect(rig.files.downloads, 0);
    expect(find.text(Strings.picturesGetting(30)), findsOneWidget);
    rig.pictures.value = const ImagePackState(installedVersion: 1);
    await tester.pumpAndSettle();
    expect(find.text(Strings.picturesHere), findsOneWidget);
  });

  testWidgets('Find by name goes to the list', (tester) async {
    await pump(tester);
    await tap(tester, byName);
    expect(find.byType(ScannerPage), findsNothing);
    expect(
      tester.widget<BookTabs>(find.byType(BookTabs)).selected,
      HomeTab.missing.index,
    );
  });
}
