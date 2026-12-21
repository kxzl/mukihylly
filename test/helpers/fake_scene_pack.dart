import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/pack_file.dart';
import 'package:mukihylly/data/scene_pack_repository.dart';
import 'package:mukihylly/models/manifest.dart';

import 'fake_catalog.dart';
import 'fake_pack.dart' show tinyPng;

/// One `diorama` block of test scene [id]: a sky and one strip with a shadow.
Map<String, Object?> sceneBlock(String id, {bool dark = false}) {
  final suffix = dark ? '-dark' : '';
  return {
    'sky': '$id/sky-tall$suffix.webp',
    'strips': [
      {
        'file': '$id/strip-1$suffix.webp',
        'shadow': '$id/shadow-1.webp',
        'y': 0.1,
        'x': 0.0,
        'w': 1.0,
      },
    ],
    'front': 0,
  };
}

/// The index entry of test scene [id], as `tools/scenes/build_pack.py` writes
/// it. Invented ids and titles only.
Map<String, Object?> sceneEntry(String id, {String style = 'pencil'}) => {
  'id': id,
  'title': 'Test ${id.split('-').last}',
  'style': style,
  'diorama': sceneBlock(id),
  'diorama_dark': sceneBlock(id, dark: true),
};

/// The files test scene [id] names.
List<String> sceneFiles(String id) => [
  '$id/sky-tall.webp',
  '$id/strip-1.webp',
  '$id/shadow-1.webp',
  '$id/sky-tall-dark.webp',
  '$id/strip-1-dark.webp',
];

/// The bytes of a scene pack with the scenes [ids] (every picture a 1 by 1
/// PNG). [index] replaces the index text; [skip] leaves files out.
Future<Uint8List> makeScenePack(
  Directory temp,
  List<String> ids, {
  String? index,
  Set<String> skip = const {},
}) async {
  final writer = PackWriter()
    ..addBytes(
      scenePackIndex,
      utf8.encode(
        index ??
            jsonEncode({
              'schema': 1,
              'scenes': [for (final id in ids) sceneEntry(id)],
            }),
      ),
    );
  for (final id in ids) {
    for (final name in sceneFiles(id)) {
      if (!skip.contains(name)) writer.addBytes(name, tinyPng);
    }
  }
  final file = File('${temp.path}/build-${ids.join('_')}.mkh');
  await writer.writeTo(file);
  final bytes = file.readAsBytesSync();
  file.deleteSync();
  return bytes;
}

/// The manifest entry for scene pack [bytes] of [version].
ManifestFile scenePackEntry(Uint8List bytes, {int version = 1}) => ManifestFile(
  url: 'scenes.pack',
  sha256: sha256.convert(bytes).toString(),
  bytes: bytes.length,
  version: version,
);

/// A refresh that holds a manifest and never fetches: its address only
/// resolves the pack URL.
class HeldRefresh extends CatalogRefresh {
  HeldRefresh([this.held])
    : super(
        repository: fakeRepository(),
        manifestUrl: 'https://host.test/manifest.json',
      );

  Manifest? held;

  @override
  Manifest? get manifest => held;

  /// A manifest with the scene pack [entry] (and no image pack).
  static Manifest withScenes(ManifestFile? entry, {bool images = true}) =>
      Manifest(
        version: 2,
        imagesEnabled: images,
        catalog: ManifestFile(url: 'c.json', sha256: 'cd' * 32),
        scenes: entry,
      );

  void change(Manifest? next) {
    held = next;
    notifyListeners();
  }
}
