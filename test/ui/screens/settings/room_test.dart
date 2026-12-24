// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/data/recognition_repository.dart';
import 'package:mukihylly/data/recognition_state.dart';
import 'package:mukihylly/data/scene_pack_repository.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/routes.dart';

import '../../../helpers/answers.dart';
import '../../../helpers/fake_catalog.dart';
import '../../../helpers/fake_pack.dart';

/// Removing takes the pack away at once, without a disk.
class _Pack extends ImagePackRepository {
  _Pack(FakeRefresh refresh)
    : super(
        documents: () async => throw StateError('no disk'),
        refresh: refresh,
      );

  @override
  Future<void> remove() async => value = const ImagePackState();
}

class _Scenes extends ScenePackRepository {
  _Scenes(FakeRefresh refresh)
    : super(
        documents: () async => throw StateError('no disk'),
        refresh: refresh,
      );

  @override
  Future<void> remove() async => value = const ImagePackState();
}

class _Files extends RecognitionRepository {
  _Files(FakeRefresh refresh)
    : super(
        documents: () async => throw StateError('no disk'),
        refresh: refresh,
      );

  @override
  Future<void> remove() async => value = const RecognitionState();
}

void main() {
  tearDown(() => AppConfig.debugCatalogPictures = null);

  final row = find.byKey(const ValueKey('room-row'));

  Future<void> start(WidgetTester tester, {required bool installed}) async {
    tester.view.physicalSize = const Size(1080, 6000);
    addTearDown(tester.view.reset);
    final refresh = FakeRefresh();
    final store = fakeCollection();
    final pack = _Pack(refresh);
    final scenes = _Scenes(refresh);
    final files = _Files(refresh);
    if (installed) {
      pack.value = const ImagePackState(installedVersion: 1);
      scenes.value = const ImagePackState(installedVersion: 1);
      files.value = const RecognitionState(hasModel: true, hasVectors: true);
    }
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MukihyllyApp(
        repository: fakeRepository(catalog: sampleCatalog()),
        collection: store,
        refresh: refresh,
        imagePack: pack,
        scenePack: scenes,
        recognitionFiles: files,
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacementNamed(AppRoutes.pictures);
    await tester.pumpAndSettle();
  }

  testWidgets('no row while there is nothing to remove', (tester) async {
    await start(tester, installed: false);
    expect(row, findsNothing);
  });

  testWidgets('each removal asks first; then the page says there is nothing, '
      'with a way back', (tester) async {
    await start(tester, installed: true);
    await tester.tap(row);
    await tester.pumpAndSettle();

    for (final (key, title) in [
      ('room-pictures-remove', Strings.picturesRemoveAskTitle),
      ('room-scenes-remove', Strings.scenePackRemoveAskTitle),
      ('room-camera-remove', Strings.quickScanRemoveAskTitle),
    ]) {
      final button = find.byKey(ValueKey(key));
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expectAnswers(
        tester,
        red: Strings.dialogCancel,
        white: Strings.picturesRemoveButton,
        no: Strings.dialogCancel,
      );
      await tester.tap(find.text(Strings.dialogCancel));
      await tester.pumpAndSettle();
      expect(button, findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.picturesRemoveButton));
      await tester.pumpAndSettle();
      expect(button, findsNothing);
    }
    expect(find.text(Strings.roomEmpty), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('room-back')));
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    expect(find.text(Strings.picturesTitle), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('a build without catalog pictures has none to remove', (
    tester,
  ) async {
    AppConfig.debugCatalogPictures = false;
    await start(tester, installed: true);
    expect(find.text(Strings.roomStateNoPictures), findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('room-pictures-remove')), findsNothing);
    expect(find.byKey(const ValueKey('room-scenes-remove')), findsOneWidget);
  });
}
