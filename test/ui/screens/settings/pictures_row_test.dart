// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/download_failure.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/models/manifest.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/icons/pencil_icons.dart';
import 'package:mukihylly/ui/widgets/download_block.dart';
import 'package:mukihylly/ui/catalog_refresh_scope.dart';
import 'package:mukihylly/ui/image_pack_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/settings/pictures_row.dart';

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

  int checks = 0;

  /// How the next check fails, or null when it answers.
  DownloadFailure? failure;
  RefreshState _state = RefreshState.idle;

  @override
  RefreshState get state => _state;

  @override
  Future<RefreshState> checkNow() async {
    checks++;
    _state = failure == null
        ? const RefreshState(RefreshPhase.upToDate)
        : RefreshState(RefreshPhase.failed, error: 'x', failure: failure);
    notifyListeners();
    return _state;
  }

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

  final get = find.byKey(const ValueKey('settings-pictures-get'));
  final list = find.byKey(const ValueKey('settings-pictures-list'));

  testWidgets('not downloaded: why, and the size on the button', (
    tester,
  ) async {
    await pumpRow(tester, held: manifest());

    expect(text(Strings.picturesTitle), findsOneWidget);
    expect(text(Strings.picturesWhy), findsOneWidget);
    expect(text(Strings.picturesGet('6.3 MB')), findsOneWidget);
    expect(find.byType(PencilButton), findsOneWidget);
  });

  testWidgets('one tap starts it, with no question', (tester) async {
    await pumpRow(tester, held: manifest());

    await tester.tap(get);
    await tester.pumpAndSettle();
    expect(find.byType(PencilNoteDialog), findsNothing);
    expect(pack.downloads, 1);
  });

  testWidgets('without the list it offers Try again, which fetches it', (
    tester,
  ) async {
    await pumpRow(tester);
    expect(text(Strings.picturesState), findsOneWidget);

    await tester.tap(list);
    await tester.pump();
    expect(refresh.checks, 1);
  });

  testWidgets('without network Try again says so, and stays', (tester) async {
    await pumpRow(tester);
    refresh.failure = DownloadFailure.offline;

    await tester.tap(list);
    await tester.pumpAndSettle();
    expect(text(Strings.scanOffline), findsOneWidget);
    expect(list, findsOneWidget);
    await tester.tap(list);
    expect(refresh.checks, 2);
  });

  testWidgets('a list with no pack in it says it is not available', (
    tester,
  ) async {
    await pumpRow(tester, held: manifest(pack: false));
    await tester.tap(list);
    await tester.pumpAndSettle();
    expect(text(Strings.quickScanUnavailable), findsOneWidget);
    expect(list, findsOneWidget);
  });

  testWidgets('downloading: percent, strip, meanwhile and Stop', (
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
    expect(find.byType(DownloadStrip), findsOneWidget);
    expect(text(Strings.downloadMeanwhile), findsOneWidget);
    expect(get, findsNothing);

    await tester.tap(text(Strings.downloadStop));
    expect(pack.cancels, 1);
  });

  testWidgets('with an unknown size there is no strip', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(downloading: true, received: 10),
    );
    expect(text(Strings.picturesDownloadingNoSize), findsOneWidget);
    expect(find.byType(DownloadStrip), findsNothing);
  });

  testWidgets('a screen reader hears the start, half way and the end', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    ImagePackState at(int percent) => ImagePackState(
      downloading: true,
      received: 63000 * percent,
      total: 6300000,
    );
    await pumpRow(tester, held: manifest(), state: at(1));
    final said = <String>[];
    void listen() {
      final node = tester.getSemantics(
        find.bySemanticsLabel(RegExp('Downloading|pictures are')).first,
      );
      if (said.isEmpty || said.last != node.label) said.add(node.label);
    }

    listen();
    for (var percent = 2; percent <= 99; percent++) {
      pack.value = at(percent);
      await tester.pump();
      listen();
    }
    pack.value = const ImagePackState(installedVersion: 1);
    await tester.pump();
    listen();
    expect(said, [
      Strings.picturesDownloadingNoSize,
      Strings.picturesDownloading(50),
      Strings.picturesHere,
    ]);
    handle.dispose();
  });

  testWidgets('downloaded: a tick and no button', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(installedVersion: 1),
    );

    expect(text(Strings.picturesHere), findsOneWidget);
    expect(find.byType(PencilIcon), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);
  });

  testWidgets('a newer catalog offers the new pictures, one tap', (
    tester,
  ) async {
    await pumpRow(
      tester,
      held: manifest(version: 2),
      state: const ImagePackState(installedVersion: 1),
    );

    expect(text(Strings.picturesNew), findsOneWidget);
    expect(text(Strings.picturesGetNew('6.3 MB')), findsOneWidget);
    await tester.tap(get);
    await tester.pumpAndSettle();
    expect(pack.downloads, 1);
  });

  testWidgets('the same manifest version is not an update', (tester) async {
    await pumpRow(
      tester,
      held: manifest(version: 2),
      state: const ImagePackState(installedVersion: 2),
    );
    expect(text(Strings.picturesHere), findsOneWidget);
    expect(get, findsNothing);
  });

  testWidgets('the kill switch says so and offers no download', (tester) async {
    await pumpRow(tester, held: manifest(enabled: false));

    expect(text(Strings.picturesSwitchedOff), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);
  });

  for (final (failure, words) in [
    (DownloadFailure.offline, () => Strings.scanOffline),
    (DownloadFailure.noSpace, () => Strings.scanNoSpace),
    (DownloadFailure.other, () => Strings.scanFailed),
  ]) {
    testWidgets('a failed download ($failure) says why, with Try again', (
      tester,
    ) async {
      await pumpRow(
        tester,
        held: manifest(),
        state: ImagePackState(error: 'x', failure: failure),
      );
      expect(text(words()), findsOneWidget);
      expect(text(Strings.scanRetry), findsOneWidget);
      expect(text(Strings.picturesHere), findsNothing);
      await tester.tap(get);
      await tester.pumpAndSettle();
      expect(pack.downloads, 1);
    });
  }

  testWidgets('a new manifest changes the row', (tester) async {
    await pumpRow(
      tester,
      held: manifest(),
      state: const ImagePackState(installedVersion: 1),
    );
    expect(text(Strings.picturesHere), findsOneWidget);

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
