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

import '../../../helpers/answers.dart';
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

  testWidgets('not downloaded: size and a Download button that asks first', (
    tester,
  ) async {
    await pumpRow(tester, held: manifest());

    expect(find.text('Not downloaded (25.3 MB)'), findsOneWidget);
    await tester.tap(find.text(Strings.picturesDownloadButton));
    await tester.pumpAndSettle();
    expect(find.text(Strings.quickScanDownloadAskTitle), findsOneWidget);
    expect(files.downloads, 0);
    expectAnswers(
      tester,
      red: Strings.picturesDownloadButton,
      white: Strings.dialogCancel,
      no: Strings.dialogCancel,
    );
    await tester.tap(find.text(Strings.picturesDownloadButton).last);
    await tester.pumpAndSettle();
    expect(files.downloads, 1);
  });

  testWidgets('a manifest with no files offers nothing', (tester) async {
    await pumpRow(tester, held: manifest(files: false));

    expect(find.text(Strings.quickScanUnavailable), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);
  });

  testWidgets('downloading shows the percent and Cancel', (tester) async {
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
    await tester.tap(find.text(Strings.picturesCancelButton));
    expect(files.cancels, 1);
  });

  testWidgets('installed and current: Downloaded and Remove', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: RecognitionState(
        hasModel: true,
        hasVectors: true,
        modelSha: hash,
        vectorsSha: hash,
      ),
    );

    expect(find.text(Strings.quickScanDownloaded), findsOneWidget);
    expect(find.text(Strings.picturesRemoveButton), findsOneWidget);
    expect(find.text(Strings.picturesDownloadButton), findsNothing);

    await tester.tap(find.text(Strings.picturesRemoveButton));
    await tester.pumpAndSettle();
    expectAnswers(
      tester,
      red: Strings.dialogCancel,
      white: Strings.picturesRemoveButton,
      no: Strings.dialogCancel,
    );
  });

  testWidgets('new vectors in the manifest show an update', (tester) async {
    await pumpRow(
      tester,
      held: manifest(vectorsHash: 'ab' * 32),
      state: RecognitionState(
        hasModel: true,
        hasVectors: true,
        modelSha: hash,
        vectorsSha: hash,
      ),
    );

    expect(find.text('Update available (500 KB)'), findsOneWidget);
    expect(find.text(Strings.picturesUpdateButton), findsOneWidget);
  });
}
