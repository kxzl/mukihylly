import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/manifest.dart';
import '../models/scene_art.dart';
import '../strings.dart';
import 'catalog_refresh.dart';
import 'image_pack_repository.dart';
import 'pack_file.dart';
import 'scene_pack_library.dart';

/// The name of the index entry in the scene pack.
const String scenePackIndex = 'scenes-pack.json';

/// The free scene pack on the phone (manifest entry `scenes`, built by
/// `tools/scenes/build_pack.py`): extra scenes that are not bundled, so the
/// app download stays small. Free, nothing is locked behind it.
///
/// The download, its size and hash checks, the cancel and the remove are the
/// image pack's ([ImagePackRepository]). What differs: the pack is unpacked
/// into `<documents>/scene_pack/v<version>/` (`scenes-pack.json` and
/// `<scene id>/<file>`), so the scenes load as plain files, and the scenes go
/// into [ScenePackLibrary] for the Scenery list and the random pick. The
/// image kill switch does not apply: the scenes are the app's own art.
///
/// A missing, cut-off or tampered pack never crashes anything: at start it
/// counts as no pack (its scenes are not listed, a chosen one falls back to
/// the random pick); a bad download leaves the old pack in place.
class ScenePackRepository extends ImagePackRepository {
  ScenePackRepository({
    required super.documents,
    required super.refresh,
    super.newClient,
    super.connectTimeout,
    super.chunkTimeout,
  });

  /// The repository the app uses.
  factory ScenePackRepository.fromConfig(CatalogRefresh refresh) =>
      ScenePackRepository(
        documents: getApplicationDocumentsDirectory,
        refresh: refresh,
      );

  @override
  String get folderName => 'scene_pack';

  @override
  ManifestFile? get offered => refresh.manifest?.scenes;

  @override
  String get downloadFailedText => Strings.scenePackDownloadFailed;

  @override
  String get removeFailedText => Strings.scenePackRemoveFailed;

  /// The folder the files of pack [version] are unpacked into.
  static Directory filesOf(Directory folder, int? version) =>
      Directory('${folder.path}/v$version');

  /// Checks the downloaded pack, unpacks it next to the old one and then
  /// switches to it. The index must parse and every file it names must be in
  /// the pack; otherwise it throws and the old pack stays.
  @override
  Future<void> install(Directory folder, File tmp, ManifestFile entry) async {
    final reader = await PackReader.open(tmp);
    final target = filesOf(folder, entry.version);
    final scenes = parseScenePackIndex(
      utf8.decode(await reader.readBytes(scenePackIndex)),
      folder: target.path,
    );
    final files = _filesOf(scenes);
    for (final name in files) {
      if (!reader.contains(name)) {
        throw FormatException('Scene pack lacks a file', name);
      }
    }
    final part = Directory('${target.path}.part');
    if (part.existsSync()) await part.delete(recursive: true);
    final had = target.existsSync();
    try {
      for (final name in [scenePackIndex, ...files]) {
        final out = File('${part.path}/$name');
        await out.parent.create(recursive: true);
        final sink = out.openWrite();
        try {
          await sink.addStream(reader.openRead(name));
        } finally {
          await sink.close();
        }
      }
      if (target.existsSync()) await target.delete(recursive: true);
      await part.rename(target.path);
    } catch (_) {
      // On a full phone the half-unpacked files would keep it full.
      try {
        if (part.existsSync()) await part.delete(recursive: true);
      } catch (_) {
        // The next download deletes it.
      }
      rethrow;
    }
    try {
      await writeVersion(folder, entry.version);
    } catch (_) {
      // With no record of it, the new folder would only fill the phone. One
      // that was there before stays.
      if (!had) {
        try {
          await target.delete(recursive: true);
        } catch (_) {
          // The next download replaces it.
        }
      }
      rethrow;
    }
    await tmp.delete();
    await _dropOthers(folder, target);
    ScenePackLibrary.installed.value = InstalledScenes(scenes);
  }

  /// First drops what a killed app left half unpacked: with no pack on the
  /// phone, [check] and its cleanup never run.
  @override
  Future<int> readVersion(Directory folder) async {
    try {
      await for (final item in folder.list()) {
        if (item is Directory && item.path.endsWith('.part')) {
          await item.delete(recursive: true);
        }
      }
    } catch (_) {
      // No folder, or a leftover that the next download deletes.
    }
    return super.readVersion(folder);
  }

  /// Reads the unpacked index of [version] and checks that every file it
  /// names is there, then lists the scenes. Throws when anything is missing
  /// or bad, which counts as no pack.
  @override
  Future<void> check(Directory folder, int version) async {
    final target = filesOf(folder, version);
    final index = File('${target.path}/$scenePackIndex');
    final scenes = parseScenePackIndex(
      await index.readAsString(),
      folder: target.path,
    );
    for (final name in _filesOf(scenes)) {
      if (!await File('${target.path}/$name').exists()) {
        throw FileSystemException('Scene pack file is missing', name);
      }
    }
    await _dropOthers(folder, target);
    ScenePackLibrary.installed.value = InstalledScenes(scenes);
  }

  @override
  void lost() => ScenePackLibrary.installed.value = InstalledScenes.none;

  /// Every file the [scenes] name, each once.
  static List<String> _filesOf(List<PackScene> scenes) => {
    for (final scene in scenes) ...[
      ...scene.art.day.files,
      ...scene.art.dark.files,
    ],
  }.toList();

  /// Deletes the unpacked folders of other versions and half-done ones.
  /// Never throws: a leftover is tried again next time.
  static Future<void> _dropOthers(Directory folder, Directory keep) async {
    try {
      await for (final item in folder.list()) {
        if (item is Directory &&
            item.path != keep.path &&
            item.uri.pathSegments.reversed
                .firstWhere((s) => s.isNotEmpty)
                .startsWith('v')) {
          await item.delete(recursive: true);
        }
      }
    } catch (_) {
      // Next start tries again.
    }
  }
}
