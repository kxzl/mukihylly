import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/manifest.dart';
import '../strings.dart';
import 'catalog_refresh.dart';
import 'download_failure.dart';
import 'image_pack_state.dart';
import 'pack_file.dart';

/// The image pack on the phone (`docs/SPEC.md`, sections 4 and 6): download,
/// check, keep and remove. It keeps `<documents>/image_pack/pack.mkh` and
/// `pack.json` (the version). Nothing downloads until [download] is called, and
/// the UI calls it only after the user has confirmed.
///
/// The download, its checks, the cancel and the remove are shared with the
/// scene pack (`ScenePackRepository`), which overrides the protected parts:
/// its folder, its manifest entry, what it installs and what it reads back.
class ImagePackRepository extends ValueNotifier<ImagePackState> {
  ImagePackRepository({
    required this.documents,
    required this.refresh,
    this.newClient = http.Client.new,
    this.connectTimeout = const Duration(seconds: 15),
    this.chunkTimeout = const Duration(seconds: 20),
  }) : super(const ImagePackState());

  /// The repository the app uses.
  factory ImagePackRepository.fromConfig(CatalogRefresh refresh) =>
      ImagePackRepository(
        documents: getApplicationDocumentsDirectory,
        refresh: refresh,
      );

  /// The app documents folder.
  final Future<Directory> Function() documents;

  /// Gives the pack entry of the manifest and its address.
  final CatalogRefresh refresh;

  /// Makes the client for one download. It is closed afterwards, which also
  /// stops a download that is cancelled.
  final http.Client Function() newClient;

  /// How long to wait for the answer to the request.
  final Duration connectTimeout;

  /// How long to wait for the next piece of the file.
  final Duration chunkTimeout;

  bool _disposed = false;
  http.Client? _client;
  bool _cancelled = false;
  int _lastStep = -1;
  Future<void>? _running;

  @override
  void dispose() {
    _disposed = true;
    _client?.close();
    super.dispose();
  }

  void _set(ImagePackState state) {
    if (!_disposed) value = state;
  }

  /// The folder under the documents folder this pack lives in.
  @protected
  String get folderName => 'image_pack';

  /// The manifest entry to download, or null when there is nothing to get:
  /// no manifest, no pack in it, or the image kill switch is on.
  @protected
  ManifestFile? get offered {
    final entry = refresh.manifest?.images;
    return entry == null || !refresh.imagesEnabled ? null : entry;
  }

  /// The message after a failed download.
  @protected
  String get downloadFailedText => Strings.picturesDownloadFailed;

  /// The message after a failed removal.
  @protected
  String get removeFailedText => Strings.picturesRemoveFailed;

  Future<Directory> _folder() async =>
      Directory('${(await documents()).path}/$folderName');

  /// The pack file when one is on the phone, else null.
  Future<File?> packFile() async {
    if (value.installedVersion == null) return null;
    return File('${(await _folder()).path}/pack.mkh');
  }

  /// Reads what is on the phone. Never throws: a missing, unreadable or bad
  /// pack counts as no pack. A half-done download from an earlier run is
  /// deleted.
  Future<void> restore() async {
    try {
      final folder = await _folder();
      final tmp = File('${folder.path}/pack.tmp');
      if (tmp.existsSync()) tmp.deleteSync();
      final version = await readVersion(folder);
      await check(folder, version);
      _set(value.copyWith(installedVersion: version));
    } catch (_) {
      lost();
      _set(value.copyWith(clearInstalled: true));
    }
  }

  /// The version in `pack.json` of [folder]. Throws when there is none.
  @protected
  Future<int> readVersion(Directory folder) async {
    final info = File('${folder.path}/pack.json');
    final json = jsonDecode(utf8.decode(await info.readAsBytes()));
    final version = json is Map ? json['version'] : null;
    if (version is! int) throw const FormatException('No pack version');
    return version;
  }

  /// Checks the installed pack of [version] in [folder] at start-up. Throws
  /// when it is missing or bad, which counts as no pack.
  @protected
  Future<void> check(Directory folder, int version) async {
    await PackReader.open(File('${folder.path}/pack.mkh'));
  }

  /// The pack on the phone turned out to be missing or bad ([restore]), or
  /// was removed ([remove]).
  @protected
  void lost() {}

  /// Downloads the pack named in the manifest. Does nothing if a download
  /// runs, the manifest names no pack or the catalog kill switch is on. Never
  /// throws: a failure ends up in [ImagePackState.error], the temp file is
  /// deleted and an old pack stays.
  Future<void> download() =>
      _running ??= _download().whenComplete(() => _running = null);

  Future<void> _download() async {
    final entry = offered;
    if (entry == null) return;
    _cancelled = false;
    _set(
      ImagePackState(
        installedVersion: value.installedVersion,
        downloading: true,
        total: entry.bytes,
      ),
    );
    File? tmp;
    IOSink? sink;
    try {
      final uri = refresh.resolveUrl(entry.url);
      final folder = await _folder();
      await folder.create(recursive: true);
      tmp = File('${folder.path}/pack.tmp');
      sink = tmp.openWrite();
      final client = _client = newClient();
      final digest = _DigestSink();
      final hasher = sha256.startChunkedConversion(digest);

      final response = await client
          .send(http.Request('GET', uri))
          .timeout(connectTimeout);
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}', uri);
      }
      var received = 0;
      _lastStep = -1;
      final expected = entry.bytes;
      await for (final chunk in response.stream.timeout(chunkTimeout)) {
        if (_cancelled) throw const _Cancelled();
        received += chunk.length;
        if (expected != null && received > expected) {
          throw const FormatException('Pack is larger than the manifest says');
        }
        sink.add(chunk);
        hasher.add(chunk);
        await sink.flush();
        _progress(received, expected);
      }
      if (_cancelled) throw const _Cancelled();
      hasher.close();
      await sink.close();
      sink = null;
      if (expected != null && received != expected) {
        throw const FormatException('Pack is shorter than the manifest says');
      }
      if (digest.value.toString() != entry.sha256) {
        throw const FormatException('Pack hash does not match');
      }
      await install(folder, tmp, entry);
      _set(ImagePackState(installedVersion: entry.version));
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {
        // The download already failed; this is the error that counts.
      }
      try {
        if (tmp != null && tmp.existsSync()) tmp.deleteSync();
      } catch (_) {
        // Next start deletes it.
      }
      _set(
        ImagePackState(
          installedVersion: value.installedVersion,
          error: _cancelled ? null : downloadFailedText,
          failure: _cancelled ? null : downloadFailureOf(e),
        ),
      );
    } finally {
      _client?.close();
      _client = null;
    }
  }

  /// Tells the user about the progress, but only when the whole percent
  /// changes (or every 256 KB when the size is unknown), so a fast download
  /// does not rebuild the row on every chunk.
  void _progress(int received, int? total) {
    final step = total != null && total > 0
        ? received * 100 ~/ total
        : received ~/ (256 * 1024);
    if (step == _lastStep) return;
    _lastStep = step;
    _set(value.copyWith(received: received));
  }

  /// Puts the downloaded [tmp] in place of the old pack, once its size and
  /// hash have been checked. Throws when the file is bad: then the old pack
  /// stays and the caller deletes [tmp]. The image pack checks that the
  /// header reads, moves the file into place and records its version.
  @protected
  Future<void> install(Directory folder, File tmp, ManifestFile entry) async {
    // The header must be readable before the pack replaces an old one.
    await PackReader.open(tmp);
    // The version is written (the step a full phone fails at) before the pack
    // takes its place: a new pack under the old version would be read with the
    // old offsets.
    final version = await _stageVersion(folder, entry.version);
    await tmp.rename('${folder.path}/pack.mkh');
    try {
      await version.rename('${folder.path}/pack.json');
    } on FileSystemException {
      // The new pack is in use all the same. The next start reads the old
      // version and offers the update again.
    }
  }

  Future<File> _stageVersion(Directory folder, int? version) async {
    final part = File('${folder.path}/pack.json.part');
    return part.writeAsString(jsonEncode({'version': version}), flush: true);
  }

  /// Records [version] in `pack.json` of [folder], through a second file, so
  /// a cut-off write never leaves a half file.
  @protected
  Future<void> writeVersion(Directory folder, int? version) async {
    final part = await _stageVersion(folder, version);
    await part.rename('${folder.path}/pack.json');
  }

  /// Stops a running download and deletes its temp file. The old pack stays.
  void cancel() {
    if (!value.downloading) return;
    _cancelled = true;
    _client?.close();
  }

  /// Deletes the pack and its folder. A running download is stopped first.
  Future<void> remove() async {
    cancel();
    await _running;
    try {
      final folder = await _folder();
      lost();
      if (folder.existsSync()) await folder.delete(recursive: true);
      _set(const ImagePackState());
    } catch (_) {
      _set(value.copyWith(error: removeFailedText));
    }
  }
}

/// Stops a download on purpose; not an error for the user.
class _Cancelled implements Exception {
  const _Cancelled();
}

/// Collects the one digest a chunked hash produces.
class _DigestSink implements Sink<Digest> {
  late final Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
