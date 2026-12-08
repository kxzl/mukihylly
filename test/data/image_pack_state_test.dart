import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/models/manifest.dart';

final String hash = 'ab' * 32;

Manifest manifest({bool enabled = true, int? version = 3}) => Manifest(
  version: 1,
  imagesEnabled: enabled,
  catalog: ManifestFile(url: 'c', sha256: hash),
  images: version == null
      ? null
      : ManifestFile(url: 'p', sha256: hash, bytes: 10, version: version),
);

void main() {
  test('percent is null unless a download with a known size runs', () {
    expect(const ImagePackState().percent, isNull);
    expect(
      const ImagePackState(downloading: true, received: 5).percent,
      isNull,
    );
    expect(
      const ImagePackState(downloading: true, received: 5, total: 10).percent,
      50,
    );
    expect(
      const ImagePackState(downloading: true, received: 99, total: 10).percent,
      100,
    );
    expect(const ImagePackState(received: 5, total: 10).percent, isNull);
  });

  group('packView', () {
    test('no pack is Not downloaded, with or without a manifest', () {
      expect(packView(const ImagePackState(), null), PackView.notDownloaded);
      expect(
        packView(const ImagePackState(), manifest()),
        PackView.notDownloaded,
      );
    });

    test('a pack is Downloaded, or an Update when the manifest is higher', () {
      const state = ImagePackState(installedVersion: 3);
      expect(packView(state, manifest()), PackView.downloaded);
      expect(packView(state, manifest(version: 4)), PackView.updateAvailable);
      expect(packView(state, manifest(version: 2)), PackView.downloaded);
      expect(packView(state, manifest(version: null)), PackView.downloaded);
      expect(packView(state, null), PackView.downloaded);
    });

    test('the kill switch beats everything but a running download', () {
      const state = ImagePackState(installedVersion: 1);
      expect(packView(state, manifest(enabled: false)), PackView.switchedOff);
      expect(
        packView(const ImagePackState(), manifest(enabled: false)),
        PackView.switchedOff,
      );
      expect(
        packView(
          const ImagePackState(installedVersion: 1, downloading: true),
          manifest(enabled: false),
        ),
        PackView.downloading,
      );
    });
  });
}
