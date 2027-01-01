import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/data/pack_image_provider.dart';
import 'package:mukihylly/models/mug.dart';

import '../helpers/fake_pack.dart';
import '../helpers/wait_for.dart';

const Mug lantern = Mug(id: 'm1', name: 'Lantern', image: 'm1.webp');
const Mug plain = Mug(id: 'm2', name: 'No picture');
const Mug missing = Mug(id: 'm3', name: 'Not in pack', image: 'm3.webp');

void main() {
  late Directory temp;
  late PackProbe probe;

  setUp(() => temp = Directory.systemTemp.createTempSync('catalog_images'));
  tearDown(() {
    probe.dispose();
    temp.deleteSync(recursive: true);
  });

  PackProbe make({bool enabled = true, bool restored = true}) =>
      probe = PackProbe(temp, enabled: enabled, restored: restored);

  /// Waits until the pack is open and the pictures are on.
  Future<void> pictures() =>
      waitFor(() => probe.images.active, reason: 'the pack to open');

  String? name(ImageProvider? provider) =>
      provider is PackImageProvider ? provider.name : null;

  test('with no pack every mug has no picture and nothing is opened', () async {
    make();
    await letItNotHappen();

    expect(probe.images.forMug(lantern), isNull);
    expect(probe.opens, 0);
    expect(probe.reads, isEmpty);
  });

  test('with a pack, a mug gets the entry named by its image', () async {
    await writePack(temp, [1, 2]);
    make().install();
    await pictures();

    expect(name(probe.images.forMug(lantern)), 'm1.webp');
    expect(probe.images.active, isTrue);
    expect(probe.opens, 1);
  });

  test('a mug with no image, or a name not in the pack, has none', () async {
    await writePack(temp, [1, 2]);
    make().install();
    await pictures();

    expect(probe.images.forMug(plain), isNull);
    expect(probe.images.forMug(missing), isNull);
  });

  test('the pack is opened once and no entry is read by forMug', () async {
    await writePack(temp, [1, 2]);
    make().install();
    await pictures();

    for (var i = 0; i < 20; i++) {
      probe.images.forMug(lantern);
    }

    expect(probe.opens, 1);
    expect(probe.reads, isEmpty);
  });

  test('two lookups for one mug give equal providers', () async {
    await writePack(temp, [1]);
    make().install();
    await pictures();

    expect(probe.images.forMug(lantern), probe.images.forMug(lantern));
  });

  group('cut-out entries', () {
    test('a flagged entry is a cut-out, a plain one is not', () async {
      await writePack(temp, [1, 4], cutouts: {1});
      make().install();
      await pictures();

      expect(probe.images.isCutout(lantern), isTrue);
      expect(
        probe.images.isCutout(
          const Mug(id: 'm4', name: 'Plain', image: 'm4.webp'),
        ),
        isFalse,
      );
    });

    test(
      'no image, a name not in the pack, or no pack is no cut-out',
      () async {
        make();
        expect(probe.images.isCutout(lantern), isFalse, reason: 'no pack yet');

        await writePack(temp, [1], cutouts: {1});
        probe.install();
        await pictures();

        expect(probe.images.isCutout(plain), isFalse);
        expect(probe.images.isCutout(missing), isFalse);
      },
    );

    test('the kill switch hides the flag with the picture', () async {
      await writePack(temp, [1], cutouts: {1});
      make(enabled: false).install();
      await letItNotHappen();

      expect(probe.images.isCutout(lantern), isFalse);
    });

    test('asking reads no entry', () async {
      await writePack(temp, [1], cutouts: {1});
      make().install();
      await pictures();

      for (var i = 0; i < 20; i++) {
        probe.images.isCutout(lantern);
      }

      expect(probe.reads, isEmpty);
    });
  });

  group('the credit of a picture', () {
    Mug mug(String? credit) =>
        Mug(id: 'm1', name: 'Lantern', image: 'm1.webp', photoCredit: credit);

    Future<void> open(Map<int, String> credits, {bool enabled = true}) async {
      await writePack(temp, [1], credits: credits);
      make(enabled: enabled).install();
      if (enabled) {
        await pictures();
      } else {
        await letItNotHappen();
      }
    }

    test(
      'a pack from before the credit never shows the catalog name',
      () async {
        await open(const {});

        expect(probe.images.forMug(mug('Test Person')), isNotNull);
        expect(probe.images.creditOf(mug('Test Person')), isNull);
        expect(probe.images.creditOf(mug('')), isNull);
      },
    );

    test('the name the pack and the catalog agree on is shown', () async {
      await open({1: 'Test Person'});

      expect(probe.images.creditOf(mug('Test Person')), 'Test Person');
    });

    test('another or no name in the catalog gives "a collector"', () async {
      await open({1: 'Test Person'});

      expect(probe.images.creditOf(mug('Other Person')), '');
      expect(probe.images.creditOf(mug('')), '');
      expect(probe.images.creditOf(mug(null)), '');
    });

    test('a nameless picture never gets a name from the catalog', () async {
      await open({1: ''});

      expect(probe.images.creditOf(mug('Test Person')), '');
    });

    test('no picture, no credit', () async {
      await open({1: 'Test Person'}, enabled: false);

      expect(probe.images.creditOf(mug('Test Person')), isNull);
      expect(probe.images.creditOf(plain), isNull);
    });
  });

  group('the kill switch', () {
    test('on from the start: nothing is opened or read', () async {
      await writePack(temp, [1, 2]);
      make(enabled: false).install();
      await letItNotHappen();

      expect(probe.images.forMug(lantern), isNull);
      expect(probe.images.active, isFalse);
      expect(probe.opens, 0);
      expect(probe.reads, isEmpty);
    });

    test('hides catalog pictures but never the own photo', () async {
      await writePack(temp, [1]);
      make(enabled: false).install();
      await letItNotHappen();
      final own = MemoryImage(tinyPng);

      expect(probe.images.forMug(lantern, own: own), same(own));
      expect(probe.images.forMug(lantern), isNull);
    });

    test('an own photo wins over the pack when pictures are on', () async {
      await writePack(temp, [1]);
      make().install();
      await pictures();
      final own = MemoryImage(tinyPng);

      expect(probe.images.forMug(lantern, own: own), same(own));
    });

    test(
      'turning on again brings the pictures back with no download',
      () async {
        await writePack(temp, [1]);
        make().install();
        await pictures();
        var notified = 0;
        probe.images.addListener(() => notified++);

        probe.refresh.setEnabled(false);
        expect(probe.images.forMug(lantern), isNull);
        expect(notified, 1);

        probe.refresh.setEnabled(true);
        await pictures();

        expect(name(probe.images.forMug(lantern)), 'm1.webp');
        expect(probe.pack.value.downloading, isFalse);
        expect(probe.reads, isEmpty);
      },
    );

    test('the flag is not trusted before the manifest is read', () async {
      await writePack(temp, [1]);
      make(restored: false).install();
      await letItNotHappen();

      expect(probe.images.forMug(lantern), isNull);
      expect(probe.opens, 0);

      probe.refresh.setRestored(true);
      await pictures();

      expect(name(probe.images.forMug(lantern)), 'm1.webp');
    });
  });

  group('a bad pack', () {
    test('a corrupt pack file gives no pictures and no error', () async {
      File('${temp.path}/image_pack/pack.mkh')
        ..createSync(recursive: true)
        ..writeAsStringSync('this is not a pack');
      make();
      final tried = nextNotification(probe.images);
      probe.install();
      await tried;

      expect(probe.images.forMug(lantern), isNull);
      expect(probe.images.active, isFalse);
    });

    test('a missing pack file gives no pictures', () async {
      make();
      final tried = nextNotification(probe.images);
      probe.install();
      await tried;

      expect(probe.images.forMug(lantern), isNull);
    });

    test('a corrupt pack is tried once, not on every change', () async {
      File('${temp.path}/image_pack/pack.mkh')
        ..createSync(recursive: true)
        ..writeAsStringSync('nope');
      make();
      final tried = nextNotification(probe.images);
      probe.install();
      await tried;

      probe.pack.value = const ImagePackState(
        installedVersion: 1,
        downloading: true,
        received: 5,
      );
      await letItNotHappen();

      expect(probe.opens, 1);
    });
  });

  group('the pack changes', () {
    test('removing the pack drops the pictures', () async {
      await writePack(temp, [1]);
      make().install();
      await pictures();
      expect(probe.images.forMug(lantern), isNotNull);

      probe.pack.value = const ImagePackState();

      expect(probe.images.forMug(lantern), isNull);
    });

    test('a new version is opened again and replaces the reader', () async {
      await writePack(temp, [1]);
      make().install();
      await pictures();
      final first = probe.images.forMug(lantern);

      await writePack(temp, [1, 2]);
      probe.install(2);
      await pictures();

      expect(probe.opens, 2);
      expect(probe.images.forMug(lantern), isNot(first));
      expect(name(probe.images.forMug(plain.copyImage('m2.webp'))), 'm2.webp');
    });

    test('download progress does not reopen or notify', () async {
      await writePack(temp, [1]);
      make().install();
      await pictures();
      var notified = 0;
      probe.images.addListener(() => notified++);

      for (var i = 1; i <= 50; i++) {
        probe.pack.value = ImagePackState(
          installedVersion: 1,
          downloading: true,
          received: i,
          total: 100,
        );
      }

      expect(notified, 0);
      expect(probe.opens, 1);
    });

    test('dispose while the pack opens does not throw', () async {
      await writePack(temp, [1]);
      make().install();
      await waitFor(() => probe.opens == 1, reason: 'the pack to be opened');

      probe.images.dispose();
      await letItNotHappen();
      // The tearDown disposes it again through the probe, so make a fresh one.
      probe = PackProbe(temp);
    });
  });

  test('arrivals count a pack downloaded, not one there at start', () async {
    await writePack(temp, [0]);
    probe = PackProbe(temp);
    Future<void> opened() => waitFor(() => probe.images.active);

    probe.install();
    await opened();
    expect(probe.images.arrivals, 0);

    probe.pack.value = const ImagePackState();
    probe.pack.value = const ImagePackState(downloading: true);
    probe.pack.value = const ImagePackState(installedVersion: 2);
    await opened();
    expect(probe.images.arrivals, 1);

    // A download that failed leaves nothing to tell of.
    probe.pack.value = const ImagePackState();
    probe.pack.value = const ImagePackState(downloading: true);
    probe.pack.value = const ImagePackState(error: 'x');
    probe.pack.value = const ImagePackState(installedVersion: 3);
    await opened();
    expect(probe.images.arrivals, 1);
  });
}

extension on Mug {
  Mug copyImage(String image) => Mug(id: id, name: name, image: image);
}
