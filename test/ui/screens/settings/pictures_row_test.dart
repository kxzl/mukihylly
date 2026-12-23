// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/catalog_refresh_scope.dart';
import 'package:mukihylly/ui/image_pack_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/settings/pictures_row.dart';

import '../../../helpers/answers.dart';
import '../../../helpers/fake_catalog.dart';

final String hash = 'cd' * 32;

Manifest manifest({bool enabled = true, int version = 1, bool pack = true}) =>
    Manifest(
      version: 2,
      imagesEnabled: enabled,
      catalog: ManifestFile(url: 'c.json', sha256: hash),
      images: pack
          ? ManifestFile(
              url: 'images.pack',
              sha256: hash,
              bytes: 6300000,
              version: version,
            )
          : null,
    );

/// A refresh that holds a manifest and never touches the disk or the network.
class _FakeRefresh extends CatalogRefresh {
  _FakeRefresh(this.held)
    : super(repository: fakeRepository(), manifestUrl: '');

  Manifest? held;

  @override
  Manifest? get manifest => held;

  void change(Manifest? next) {
    held = next;
    notifyListeners();
  }
}

/// A pack that records the calls and does nothing else.
class _SpyPack extends ImagePackRepository {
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
  late _FakeRefresh refresh;
  late _SpyPack pack;

  Future<void> pumpRow(
    WidgetTester tester, {
    Manifest? held,
    ImagePackState state = const ImagePackState(),
    Widget Function(Widget row)? wrap,
  }) async {
    refresh = _FakeRefresh(held);
    pack = _SpyPack(refresh)..value = state;
    addTearDown(pack.dispose);
    addTearDown(refresh.dispose);
    const row = PicturesRow();
    await tester.pumpWidget(
      CatalogRefreshScope(
        refresh: refresh,
        child: ImagePackScope(
          pack: pack,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(body: wrap == null ? row : wrap(row)),
          ),
        ),
      ),
    );
  }

  Finder text(String value) => find.text(value);

  testWidgets('Not downloaded with the size and a Download button', (
    tester,
  ) async {
    await pumpRow(tester, held: manifest());

    expect(text(Strings.picturesTitle), findsOneWidget);
    expect(text('Not downloaded (6.3 MB)'), findsOneWidget);
    expect(text(Strings.picturesDownloadButton), findsOneWidget);
    expect(text(Strings.picturesRemoveButton), findsNothing);
  });

  testWidgets('with no manifest it says Not downloaded and offers nothing', (
    tester,
  ) async {
    await pumpRow(tester);

    expect(text(Strings.picturesState), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);
  });

  testWidgets('a manifest with no pack offers nothing', (tester) async {
    await pumpRow(tester, held: manifest(pack: false));

    expect(text(Strings.picturesState), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);
  });

  testWidgets('Downloading shows the percent and a Cancel button', (
    tester,
  ) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(
        downloading: true,
        received: 2520000,
        total: 6300000,
      ),
    );

    expect(text('Downloading 40%'), findsOneWidget);
    expect(text(Strings.picturesCancelButton), findsOneWidget);
    expect(text(Strings.picturesDownloadButton), findsNothing);
    expect(text(Strings.picturesRemoveButton), findsNothing);

    await tester.tap(text(Strings.picturesCancelButton));
    expect(pack.cancels, 1);
  });

  testWidgets('Downloading with an unknown size says only Downloading', (
    tester,
  ) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(downloading: true, received: 10),
    );

    expect(text(Strings.picturesDownloadingNoSize), findsOneWidget);
  });

  testWidgets('Downloaded has a Remove button and no Download', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(installedVersion: 1),
    );

    expect(text(Strings.picturesDownloaded), findsOneWidget);
    expect(text(Strings.picturesRemoveButton), findsOneWidget);
    expect(text(Strings.picturesDownloadButton), findsNothing);
    expect(text(Strings.picturesUpdateButton), findsNothing);
  });

  testWidgets('a higher manifest version says Update available', (
    tester,
  ) async {
    await pumpRow(
      tester,
      held: manifest(version: 2),
      state: const ImagePackState(installedVersion: 1),
    );

    expect(text('Update available (6.3 MB)'), findsOneWidget);
    expect(text(Strings.picturesUpdateButton), findsOneWidget);
    expect(text(Strings.picturesRemoveButton), findsOneWidget);
  });

  testWidgets('the same manifest version is not an update', (tester) async {
    await pumpRow(
      tester,
      held: manifest(version: 2),
      state: const ImagePackState(installedVersion: 2),
    );

    expect(text(Strings.picturesDownloaded), findsOneWidget);
    expect(text(Strings.picturesUpdateButton), findsNothing);
  });

  testWidgets('the kill switch says so and offers no download', (tester) async {
    await pumpRow(tester, held: manifest(enabled: false));

    expect(text(Strings.picturesSwitchedOff), findsOneWidget);
    expect(text(Strings.picturesDownloadButton), findsNothing);
    expect(text(Strings.picturesUpdateButton), findsNothing);
  });

  testWidgets('the kill switch with a pack on the phone still allows Remove', (
    tester,
  ) async {
    await pumpRow(
      tester,
      held: manifest(enabled: false, version: 5),
      state: const ImagePackState(installedVersion: 1),
    );

    expect(text(Strings.picturesSwitchedOff), findsOneWidget);
    expect(text(Strings.picturesUpdateButton), findsNothing);
    expect(text(Strings.picturesRemoveButton), findsOneWidget);
  });

  testWidgets('an error line shows under the state', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: ImagePackState(error: Strings.picturesDownloadFailed),
    );

    expect(text(Strings.picturesDownloadFailed), findsOneWidget);
    expect(text('Not downloaded (6.3 MB)'), findsOneWidget);
    expect(text(Strings.picturesDownloadButton), findsOneWidget);
  });

  testWidgets('Download asks first and shows the size', (tester) async {
    await pumpRow(tester, held: manifest());

    await tester.tap(text(Strings.picturesDownloadButton));
    await tester.pumpAndSettle();

    expect(text(Strings.picturesDownloadAskTitle), findsOneWidget);
    expect(text(Strings.picturesDownloadAsk('6.3 MB')), findsOneWidget);
    expectAnswers(
      tester,
      red: Strings.picturesDownloadButton,
      white: Strings.dialogCancel,
      no: Strings.dialogCancel,
    );
    expect(pack.downloads, 0);

    await tester.tap(text(Strings.dialogCancel));
    await tester.pumpAndSettle();
    expect(pack.downloads, 0);
    expect(text(Strings.picturesDownloadAskTitle), findsNothing);

    await tester.tap(text(Strings.picturesDownloadButton));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(PencilNoteDialog),
        matching: text(Strings.picturesDownloadButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(pack.downloads, 1);
  });

  testWidgets('Update asks first too', (tester) async {
    await pumpRow(
      tester,
      held: manifest(version: 2),
      state: const ImagePackState(installedVersion: 1),
    );

    await tester.tap(text(Strings.picturesUpdateButton));
    await tester.pumpAndSettle();
    expect(text(Strings.picturesUpdateAskTitle), findsOneWidget);
    expectAnswers(
      tester,
      red: Strings.picturesUpdateButton,
      white: Strings.dialogCancel,
      no: Strings.dialogCancel,
    );
    expect(pack.downloads, 0);

    await tester.tap(
      find.descendant(
        of: find.byType(PencilNoteDialog),
        matching: text(Strings.picturesUpdateButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(pack.downloads, 1);
  });

  testWidgets('Remove asks first', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(installedVersion: 1),
    );

    await tester.tap(text(Strings.picturesRemoveButton));
    await tester.pumpAndSettle();
    expect(text(Strings.picturesRemoveAskTitle), findsOneWidget);
    expectAnswers(
      tester,
      red: Strings.dialogCancel,
      white: Strings.picturesRemoveButton,
      no: Strings.dialogCancel,
    );
    expect(pack.removes, 0);

    await tester.tap(text(Strings.dialogCancel));
    await tester.pumpAndSettle();
    expect(pack.removes, 0);

    await tester.tap(text(Strings.picturesRemoveButton));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(PencilNoteDialog),
        matching: text(Strings.picturesRemoveButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(pack.removes, 1);
  });

  testWidgets('every ask is a sticky note: a tap outside or Back is a No', (
    tester,
  ) async {
    await pumpRow(
      tester,
      held: manifest(version: 2),
      state: const ImagePackState(installedVersion: 1),
    );

    for (final button in [
      Strings.picturesUpdateButton,
      Strings.picturesRemoveButton,
    ]) {
      await tester.tap(text(button));
      await tester.pumpAndSettle();
      expect(find.byType(PencilNoteDialog), findsOneWidget);
      // The dialog holds two kit buttons: Cancel and the confirm.
      expect(
        find.descendant(
          of: find.byType(PencilNoteDialog),
          matching: find.byType(PencilButton),
        ),
        findsNWidgets(2),
      );

      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.byType(PencilNoteDialog), findsNothing);

      await tester.tap(text(button));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PencilNoteDialog), findsNothing);
    }
    expect(pack.downloads, 0);
    expect(pack.removes, 0);
  });

  testWidgets('a new manifest changes the row', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(installedVersion: 1),
    );
    expect(text(Strings.picturesDownloaded), findsOneWidget);

    refresh.change(manifest(enabled: false));
    await tester.pump();

    expect(text(Strings.picturesSwitchedOff), findsOneWidget);
  });

  testWidgets('progress rebuilds only the row', (tester) async {
    var outsideBuilds = 0;
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(
        downloading: true,
        received: 0,
        total: 6300000,
      ),
      wrap: (row) => Column(
        children: [
          Builder(
            builder: (_) {
              outsideBuilds++;
              return const SizedBox(height: 10);
            },
          ),
          row,
        ],
      ),
    );
    final before = outsideBuilds;
    var rowBuilds = 0;
    pack.addListener(() => rowBuilds++);

    for (var percent = 1; percent <= 50; percent++) {
      pack.value = ImagePackState(
        downloading: true,
        received: 63000 * percent,
        total: 6300000,
      );
      await tester.pump();
    }

    expect(rowBuilds, 50);
    expect(text('Downloading 50%'), findsOneWidget);
    expect(outsideBuilds, before);
  });
}
