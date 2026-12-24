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
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/ui/collection_scope.dart';
import 'package:mukihylly/ui/screens/find_pictures_offer.dart';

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

  Future<void> pump(
    WidgetTester tester, {
    Manifest? held,
    ImagePackState state = const ImagePackState(),
  }) async {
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
              home: const Scaffold(body: FindPicturesOffer()),
            ),
          ),
        ),
      ),
    );
  }

  final get = find.byKey(const ValueKey('find-pictures-get'));

  testWidgets('offers the pictures with their size and gets them', (
    tester,
  ) async {
    await pump(tester, held: manifest());
    expect(
      find.text(Strings.findGetPictures(Strings.fileSize(6300000))),
      findsOneWidget,
    );
    await tester.tap(get);
    expect(pack.downloads, 1);
    pack.value = const ImagePackState(installedVersion: 1);
    await tester.pump();
    expect(get, findsNothing);
  });

  testWidgets('"Not now" takes it away for good', (tester) async {
    await pump(tester, held: manifest());
    await tester.tap(find.text(Strings.findPicturesNotNow));
    await tester.pump();
    expect(get, findsNothing);
    expect(store.value.settings.picturesOfferDismissed, isTrue);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('not there with the pictures, without any, or switched off', (
    tester,
  ) async {
    await pump(
      tester,
      held: manifest(),
      state: const ImagePackState(installedVersion: 1),
    );
    expect(get, findsNothing);
    await pump(tester, held: manifest(pack: false));
    expect(get, findsNothing);
    await pump(tester, held: manifest(enabled: false));
    expect(get, findsNothing);
  });

  testWidgets('not in a build without catalog pictures', (tester) async {
    AppConfig.debugCatalogPictures = false;
    addTearDown(() => AppConfig.debugCatalogPictures = null);
    await pump(tester, held: manifest());
    expect(get, findsNothing);
  });
}
