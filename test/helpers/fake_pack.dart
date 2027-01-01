import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/image_pack_repository.dart';
import 'package:mukihylly/data/image_pack_state.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/manifest.dart';

import 'fake_catalog.dart';

/// A 1 by 1 pixel PNG, written out as text so no binary file is in the repo.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA'
  'WjR9awAAAABJRU5ErkJggg==',
);

/// A refresh that holds the kill switch and never touches disk or network.
class FakeRefresh extends CatalogRefresh {
  FakeRefresh({bool enabled = true, bool restored = true})
    : _switchOn = enabled,
      _manifestRead = restored,
      super(repository: fakeRepository(), manifestUrl: '');

  bool _switchOn;
  bool _manifestRead;

  @override
  bool get imagesEnabled => _switchOn;

  @override
  bool get restored => _manifestRead;

  @override
  Manifest? get manifest => null;

  /// Turns the kill switch on (false) or off (true) and tells the listeners.
  void setEnabled(bool value) {
    _switchOn = value;
    notifyListeners();
  }

  void setRestored(bool value) {
    _manifestRead = value;
    notifyListeners();
  }
}

/// A catalog of [count] mugs `m0` to `m<count-1>`. Each names the entry
/// `m<i>.webp`, except the ones in [noImage], which name none.
Catalog catalogWithImages(int count, {Set<int> noImage = const {}}) =>
    Catalog.fromJson({
      'version': 1,
      'mugs': [
        for (var i = 0; i < count; i++)
          {
            'id': 'm$i',
            'name': 'Mug ${i.toString().padLeft(4, '0')}',
            'year': 2000 + i % 20,
            if (!noImage.contains(i)) 'image': 'm$i.webp',
          },
      ],
    });

/// Writes `<temp>/image_pack/pack.mkh` with an entry `m<i>.webp` for each
/// index in [indexes] (the bytes are [tinyPng]) and returns the file. The
/// entries whose index is in [cutouts] carry the `cutout` flag, and [credits]
/// gives the `credit` of an entry.
Future<File> writePack(
  Directory temp,
  Iterable<int> indexes, {
  Set<int> cutouts = const {},
  Map<int, String> credits = const {},
}) async {
  final writer = PackWriter();
  for (final i in indexes) {
    writer.addBytes(
      'm$i.webp',
      tinyPng,
      cutout: cutouts.contains(i),
      credit: credits[i],
    );
  }
  final file = File('${temp.path}/image_pack/pack.mkh');
  await writer.writeTo(file);
  return file;
}

/// What a test needs to watch the pictures: the opens and the entry reads.
class PackProbe {
  PackProbe(this.temp, {bool enabled = true, bool restored = true})
    : refresh = FakeRefresh(enabled: enabled, restored: restored) {
    pack = ImagePackRepository(documents: () async => temp, refresh: refresh);
    images = CatalogImages(
      pack: pack,
      refresh: refresh,
      open: (file) {
        opens++;
        return PackReader.open(file);
      },
      readEntry: (reader, name) {
        reads.add(name);
        return reader.readBytes(name);
      },
    );
  }

  final Directory temp;
  final FakeRefresh refresh;
  late final ImagePackRepository pack;
  late final CatalogImages images;

  /// How many times a pack file was opened.
  int opens = 0;

  /// The entry names that were asked for, in order.
  final List<String> reads = [];

  /// Says a pack of [version] is on the phone, as `restore` would.
  void install([int version = 1]) =>
      pack.value = ImagePackState(installedVersion: version);

  void dispose() {
    images.dispose();
    pack.dispose();
    refresh.dispose();
  }
}

/// Lets the reads and decodes of catalog pictures finish inside a widget test.
///
/// Each step of an entry read is real I/O, so this loops in real time and
/// pumps until the image cache has nothing left to load (for three rounds in a
/// row), instead of guessing how long the I/O takes on a busy machine. Wait for
/// the pack to open first (`probe.images.active`): until then no picture is
/// asked for.
Future<void> settleImages(WidgetTester tester) async {
  var quiet = 0;
  final clock = Stopwatch()..start();
  while (quiet < 3) {
    if (clock.elapsed > const Duration(seconds: 20)) {
      throw TestFailure('The pictures did not finish loading.');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump();
    final loading = PaintingBinding.instance.imageCache.pendingImageCount;
    quiet = loading == 0 ? quiet + 1 : 0;
  }
}
