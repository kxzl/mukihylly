// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/recognition_repository.dart';
import 'package:mukihylly/data/recognition_state.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/catalog_refresh_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/recognition_files_scope.dart';
import 'package:mukihylly/ui/screens/settings/quick_scan_row.dart';

import '../../../helpers/fake_catalog.dart';

final String hash = 'cd' * 32;

Manifest manifest({bool files = true, String vectorsHash = ''}) => Manifest(
  version: 2,
  catalog: ManifestFile(url: 'c.json', sha256: hash),
  vectors: files
      ? ManifestFile(
          url: 'v.vec',
          sha256: vectorsHash.isEmpty ? hash : vectorsHash,
          bytes: 500000,
        )
      : null,
  model: files
      ? ManifestFile(url: 'm.tflite', sha256: hash, bytes: 24800000)
      : null,
);

class _FakeRefresh extends CatalogRefresh {
  _FakeRefresh(this.held)
    : super(repository: fakeRepository(), manifestUrl: '');

  final Manifest? held;

  @override
  Manifest? get manifest => held;
}

class _SpyFiles extends RecognitionRepository {
  _SpyFiles(CatalogRefresh refresh)
    : super(
        documents: () async => throw StateError('no disk'),
        refresh: refresh,
      );

  int downloads = 0;
  int cancels = 0;

  @override
  Future<void> download() async => downloads++;

  @override
  void cancel() => cancels++;
}

void main() {
  late _SpyFiles files;

  Future<void> pumpRow(
    WidgetTester tester, {
    Manifest? held,
    RecognitionState state = const RecognitionState(),
  }) async {
    final refresh = _FakeRefresh(held);
    files = _SpyFiles(refresh)..value = state;
    addTearDown(files.dispose);
    addTearDown(refresh.dispose);
    await tester.pumpWidget(
      CatalogRefreshScope(
        refresh: refresh,
        child: RecognitionFilesScope(
          files: files,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: QuickScanRow()),
          ),
        ),
      ),
    );
  }

  final get = find.byKey(const ValueKey('settings-camera-get'));

  RecognitionState installed() => RecognitionState(
    hasModel: true,
    hasVectors: true,
    modelSha: hash,
    vectorsSha: hash,
  );

  testWidgets('not downloaded: the size on the button, one tap starts', (
    tester,
  ) async {
    await pumpRow(tester, held: manifest());

    expect(find.text(Strings.cameraWhy), findsOneWidget);
    expect(find.text(Strings.cameraGet('25.3 MB')), findsOneWidget);
    await tester.tap(get);
    await tester.pumpAndSettle();
    expect(find.byType(PencilNoteDialog), findsNothing);
    expect(files.downloads, 1);
  });

  testWidgets('no files in the list: says so and offers Try again', (
    tester,
  ) async {
    await pumpRow(tester, held: manifest(files: false));

    expect(find.text(Strings.picturesState), findsOneWidget);
    expect(find.text(Strings.scanRetry), findsOneWidget);
    expect(get, findsNothing);
  });

  testWidgets('downloading shows the percent and Stop', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const RecognitionState(
        downloading: true,
        received: 12650000,
        total: 25300000,
      ),
    );

    expect(find.text('Downloading 50%'), findsOneWidget);
    await tester.tap(find.text(Strings.downloadStop));
    expect(files.cancels, 1);
  });

  testWidgets('installed and current: a tick and no button', (tester) async {
    await pumpRow(tester, held: manifest(), state: installed());

    expect(find.text(Strings.scanReady), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);
  });

  testWidgets('new vectors in the manifest offer them', (tester) async {
    await pumpRow(
      tester,
      held: manifest(vectorsHash: 'ab' * 32),
      state: installed(),
    );

    expect(find.text(Strings.cameraNew), findsOneWidget);
    expect(find.text(Strings.cameraGetNew('500 KB')), findsOneWidget);
  });
}
