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
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/download_failure.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/widgets/download_block.dart';
import 'package:mukihylly/ui/widgets/pictures_offer.dart';

import '../../helpers/fake_catalog.dart';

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

  @override
  bool get imagesEnabled =>
      AppConfig.catalogPictures && (held?.imagesEnabled ?? true);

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
  late _SpyPack pack;
  late CollectionStore store;
  final covered = ValueNotifier(false);

  Future<void> pump(
    WidgetTester tester, {
    Manifest? held,
    ImagePackState state = const ImagePackState(),
    bool onShelf = false,
  }) async {
    covered.value = false;
    final refresh = _FakeRefresh(held);
    pack = _SpyPack(refresh)..value = state;
    store = fakeCollection();
    addTearDown(pack.dispose);
    addTearDown(refresh.dispose);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      CollectionScope(
        store: store,
        child: CatalogRefreshScope(
          refresh: refresh,
          child: ImagePackScope(
            pack: pack,
            child: MaterialApp(
              theme: AppTheme.light,
              home: Scaffold(
                body: ValueListenableBuilder(
                  valueListenable: covered,
                  builder: (context, hidden, _) => TickerMode(
                    enabled: !hidden,
                    child: onShelf
                        ? const PicturesOffer.shelf()
                        : const PicturesOffer.find(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  final get = find.byKey(const ValueKey('find-pictures-get'));
  final shelfGet = find.byKey(const ValueKey('shelf-pictures-get'));
  final shelfNo = find.byKey(const ValueKey('shelf-pictures-no'));
  const loading = ImagePackState(
    downloading: true,
    received: 3150000,
    total: 6300000,
  );
  const here = ImagePackState(installedVersion: 1);

  testWidgets('Find offers the pictures with their size and gets them', (
    tester,
  ) async {
    await pump(tester, held: manifest());
    expect(
      find.text(Strings.picturesGet(Strings.fileSize(6300000))),
      findsOneWidget,
    );
    expect(find.text(Strings.picturesOffer), findsNothing);
    await tester.tap(get);
    await tester.pumpAndSettle();
    expect(pack.downloads, 1);
    pack.value = here;
    await tester.pump();
    expect(get, findsNothing);
  });

  testWidgets('the shelf asks, with the size on the button', (tester) async {
    await pump(tester, held: manifest(), onShelf: true);
    expect(find.text(Strings.picturesOffer), findsOneWidget);
    expect(
      find.text(Strings.picturesGetShort(Strings.fileSize(6300000))),
      findsOneWidget,
    );
    await tester.tap(shelfGet);
    await tester.pumpAndSettle();
    expect(pack.downloads, 1);
  });

  testWidgets('downloading shows the strip and Stop, then says they are here '
      'until the page is left', (tester) async {
    await pump(tester, held: manifest(), onShelf: true);
    pack.value = loading;
    await tester.pump();
    expect(find.byType(DownloadStrip), findsOneWidget);
    expect(shelfNo, findsNothing);
    await tester.tap(find.text(Strings.downloadStop));
    expect(pack.cancels, 1);

    pack.value = here;
    await tester.pump();
    expect(find.text(Strings.picturesHere), findsOneWidget);
    expect(find.byType(PencilButton), findsNothing);

    covered.value = true;
    await tester.pump();
    covered.value = false;
    await tester.pump();
    expect(find.text(Strings.picturesHere), findsNothing);
  });

  testWidgets('a download that ran while the page was covered is not told', (
    tester,
  ) async {
    await pump(tester, held: manifest(), onShelf: true);
    covered.value = true;
    await tester.pump();
    pack.value = loading;
    await tester.pump();
    pack.value = here;
    covered.value = false;
    await tester.pump();
    expect(find.text(Strings.picturesHere), findsNothing);
  });

  testWidgets('lost network and a full phone: why, Try again, No thanks', (
    tester,
  ) async {
    for (final (failure, words) in [
      (DownloadFailure.offline, Strings.scanOffline),
      (DownloadFailure.noSpace, Strings.scanNoSpace),
    ]) {
      await pump(
        tester,
        held: manifest(),
        onShelf: true,
        state: ImagePackState(error: 'x', failure: failure),
      );
      expect(find.text(words), findsOneWidget);
      expect(find.text(Strings.scanRetry), findsOneWidget);
      expect(shelfNo, findsOneWidget);
    }
  });

  testWidgets('"No thanks" takes it away for good', (tester) async {
    for (final onShelf in [true, false]) {
      await pump(tester, held: manifest(), onShelf: onShelf);
      await tester.tap(find.text(Strings.picturesNoThanks));
      await tester.pump();
      expect(find.byType(PencilButton), findsNothing);
      expect(store.value.settings.picturesOfferDismissed, isTrue);
      await tester.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('not there with the pictures, without any, or switched off', (
    tester,
  ) async {
    for (final onShelf in [true, false]) {
      await pump(tester, held: manifest(), state: here, onShelf: onShelf);
      expect(find.byType(PencilButton), findsNothing);
      await pump(tester, held: manifest(pack: false), onShelf: onShelf);
      expect(find.byType(PencilButton), findsNothing);
      await pump(tester, held: manifest(enabled: false), onShelf: onShelf);
      expect(find.byType(PencilButton), findsNothing);
    }
  });

  testWidgets('not in a build without catalog pictures', (tester) async {
    AppConfig.debugCatalogPictures = false;
    addTearDown(() => AppConfig.debugCatalogPictures = null);
    for (final onShelf in [true, false]) {
      await pump(tester, held: manifest(), onShelf: onShelf);
      expect(find.byType(PencilButton), findsNothing);
    }
  });
}
