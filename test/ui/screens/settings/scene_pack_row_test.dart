// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/data/scene_pack_repository.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/catalog_refresh_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/scene_pack_scope.dart';
import 'package:mukihylly/ui/screens/settings/scene_pack_row.dart';

import '../../../helpers/answers.dart';
import '../../../helpers/fake_scene_pack.dart';

ManifestFile entry({int version = 1, int? bytes = 8100000}) => ManifestFile(
  url: 'scenes.pack',
  sha256: 'cd' * 32,
  bytes: bytes,
  version: version,
);

/// A scene pack that records the calls and does nothing else.
class _SpyPack extends ScenePackRepository {
  _SpyPack(CatalogRefresh refresh)
    : super(
        documents: () async => throw StateError('no disk'),
        refresh: refresh,
      );

  int downloads = 0;
  int cancels = 0;
  int removes = 0;

  @override
  Future<void> download() async => downloads++;

  @override
  void cancel() => cancels++;

  @override
  Future<void> remove() async => removes++;
}

void main() {
  late HeldRefresh refresh;
  late _SpyPack pack;

  Future<void> pumpRow(
    WidgetTester tester, {
    Manifest? held,
    ImagePackState state = const ImagePackState(),
  }) async {
    refresh = HeldRefresh(held);
    pack = _SpyPack(refresh)..value = state;
    addTearDown(pack.dispose);
    addTearDown(refresh.dispose);
    await tester.pumpWidget(
      CatalogRefreshScope(
        refresh: refresh,
        child: ScenePackScope(
          pack: pack,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: ScenePackRow()),
          ),
        ),
      ),
    );
  }

  Finder text(String value) => find.text(value);

  testWidgets('offered: free, the size and a Download button', (tester) async {
    await pumpRow(tester, held: HeldRefresh.withScenes(entry()));

    expect(text(Strings.scenePackTitle), findsOneWidget);
    expect(text('Free, not downloaded (8.1 MB)'), findsOneWidget);
    expect(text(Strings.picturesDownloadButton), findsOneWidget);
    expect(text(Strings.picturesRemoveButton), findsNothing);
  });

  testWidgets('no manifest, or one without a pack: nothing to press', (
    tester,
  ) async {
    await pumpRow(tester);
    expect(text(Strings.scenePackNotDownloadedNoSize), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);

    await pumpRow(tester, held: HeldRefresh.withScenes(null));
    expect(find.byType(PencilButton), findsNothing);
  });

  testWidgets('the image kill switch does not hide the scene pack', (
    tester,
  ) async {
    await pumpRow(tester, held: HeldRefresh.withScenes(entry(), images: false));
    expect(text(Strings.picturesDownloadButton), findsOneWidget);
  });

  testWidgets('Download asks first, with the size', (tester) async {
    await pumpRow(tester, held: HeldRefresh.withScenes(entry()));

    await tester.tap(text(Strings.picturesDownloadButton));
    await tester.pumpAndSettle();
    expect(text(Strings.scenePackDownloadAskTitle), findsOneWidget);
    expect(text(Strings.scenePackDownloadAsk('8.1 MB')), findsOneWidget);
    expectAnswers(
      tester,
      red: Strings.picturesDownloadButton,
      white: Strings.dialogCancel,
      no: Strings.dialogCancel,
    );
    expect(pack.downloads, 0);

    await tester.tap(
      find.descendant(
        of: find.byType(PencilNoteDialog),
        matching: text(Strings.picturesDownloadButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(pack.downloads, 1);
  });

  testWidgets('Downloading shows the percent and Cancel', (tester) async {
    await pumpRow(
      tester,
      held: HeldRefresh.withScenes(entry()),
      state: const ImagePackState(
        downloading: true,
        received: 4050000,
        total: 8100000,
      ),
    );
    expect(text('Downloading 50%'), findsOneWidget);
    await tester.tap(text(Strings.picturesCancelButton));
    expect(pack.cancels, 1);
  });

  testWidgets('Downloaded: says where the scenes are, Remove asks first', (
    tester,
  ) async {
    await pumpRow(
      tester,
      held: HeldRefresh.withScenes(entry()),
      state: const ImagePackState(installedVersion: 1),
    );
    expect(text(Strings.scenePackDownloaded), findsOneWidget);
    expect(text(Strings.picturesDownloadButton), findsNothing);

    await tester.tap(text(Strings.picturesRemoveButton));
    await tester.pumpAndSettle();
    expect(text(Strings.scenePackRemoveAskTitle), findsOneWidget);
    expectAnswers(
      tester,
      red: Strings.dialogCancel,
      white: Strings.picturesRemoveButton,
      no: Strings.dialogCancel,
    );
    await tester.tap(
      find.descendant(
        of: find.byType(PencilNoteDialog),
        matching: text(Strings.picturesRemoveButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(pack.removes, 1);
  });

  testWidgets('a higher pack version offers Update', (tester) async {
    await pumpRow(
      tester,
      held: HeldRefresh.withScenes(entry(version: 2)),
      state: const ImagePackState(installedVersion: 1),
    );
    expect(text('Update available (8.1 MB)'), findsOneWidget);
    expect(text(Strings.picturesUpdateButton), findsOneWidget);
    expect(text(Strings.picturesRemoveButton), findsOneWidget);
  });

  testWidgets('a failed download shows its line', (tester) async {
    await pumpRow(
      tester,
      held: HeldRefresh.withScenes(entry()),
      state: ImagePackState(error: Strings.scenePackDownloadFailed),
    );
    expect(text(Strings.scenePackDownloadFailed), findsOneWidget);
  });
}
