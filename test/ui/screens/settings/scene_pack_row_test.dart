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

  final get = find.byKey(const ValueKey('settings-scenes-get'));

  testWidgets('offered: why, and the size on the button', (tester) async {
    await pumpRow(tester, held: HeldRefresh.withScenes(entry()));

    expect(text(Strings.scenePackTitle), findsOneWidget);
    expect(text(Strings.scenesWhy), findsOneWidget);
    expect(text(Strings.scenesGet('8.1 MB')), findsOneWidget);
  });

  testWidgets('no manifest, or one without a pack: Try again', (tester) async {
    await pumpRow(tester);
    expect(text(Strings.scenePackNotDownloadedNoSize), findsOneWidget);
    expect(text(Strings.scanRetry), findsOneWidget);
    expect(get, findsNothing);

    await pumpRow(tester, held: HeldRefresh.withScenes(null));
    expect(text(Strings.scanRetry), findsOneWidget);
    expect(get, findsNothing);
  });

  testWidgets('the image kill switch does not hide the scene pack', (
    tester,
  ) async {
    await pumpRow(tester, held: HeldRefresh.withScenes(entry(), images: false));
    expect(get, findsOneWidget);
  });

  testWidgets('one tap starts it', (tester) async {
    await pumpRow(tester, held: HeldRefresh.withScenes(entry()));

    await tester.tap(get);
    await tester.pumpAndSettle();
    expect(find.byType(PencilNoteDialog), findsNothing);
    expect(pack.downloads, 1);
  });

  testWidgets('Downloading shows the percent and Stop', (tester) async {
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
    await tester.tap(text(Strings.downloadStop));
    expect(pack.cancels, 1);
  });

  testWidgets('Downloaded: says where the scenes are', (tester) async {
    await pumpRow(
      tester,
      held: HeldRefresh.withScenes(entry()),
      state: const ImagePackState(installedVersion: 1),
    );
    expect(text(Strings.scenePackDownloaded), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);
  });

  testWidgets('a higher pack version offers the new scenes', (tester) async {
    await pumpRow(
      tester,
      held: HeldRefresh.withScenes(entry(version: 2)),
      state: const ImagePackState(installedVersion: 1),
    );
    expect(text(Strings.scenesNew), findsOneWidget);
    expect(text(Strings.scenesGetNew('8.1 MB')), findsOneWidget);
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
