import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/manifest.dart';
import '../strings.dart';
import 'catalog_refresh.dart';
import 'download_failure.dart';
import 'file_download.dart';
import 'image_pack_state.dart';
import 'pack_file.dart';

/// The image pack on the phone (`docs/SPEC.md`, sections 4 and 6): download,
/// check, keep and remove. It keeps `<documents>/image_pack/pack.mkh` and
/// `pack.json` (the version). Nothing downloads until [download] is called, and
/// the UI calls it only after a tap on a button that names the size.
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

  /// Completed by [cancel]: one per download.
  Completer<void> _stopped = Completer<void>();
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

  /// True while [restore] reads the phone: nothing is offered until it is
  /// known whether the pack is there.
  bool get restoring => _restoring;
  bool _restoring = false;

  /// Reads what is on the phone. Never throws: a missing, unreadable or bad
  /// pack counts as no pack. The part of a broken download stays, for
  /// [download] to go on from.
  Future<void> restore() async {
    _restoring = true;
    try {
      final folder = await _folder();
      // Left by an app version that could not go on with a download.
      final tmp = File('${folder.path}/pack.tmp');
      if (tmp.existsSync()) tmp.deleteSync();
      final version = await readVersion(folder);
      await check(folder, version);
      _restoring = false;
      _set(value.copyWith(installedVersion: version));
    } catch (_) {
      lost();
      _restoring = false;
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
  /// throws: a failure ends up in [ImagePackState.error] and an old pack
  /// stays. What a broken connection left behind is kept (see [downloadFile]).
  Future<void> download() =>
      _running ??= _download().whenComplete(() => _running = null);

  Future<void> _download() async {
    var entry = offered;
    if (entry == null) return;
    _cancelled = false;
    final stopped = _stopped = Completer<void>();
    // The size on the button the user tapped.
    final approved = entry.bytes;
    File? part;
    try {
      for (var again = true; ; again = false) {
        _set(
          ImagePackState(
            installedVersion: value.installedVersion,
            downloading: true,
            total: entry!.bytes,
          ),
        );
        try {
          final uri = refresh.resolveUrl(entry.url);
          final folder = await _folder();
          await folder.create(recursive: true);
          _lastStep = -1;
          final total = entry.bytes;
          part = await downloadFile(
            client: _client = newClient(),
            uri: uri,
            entry: entry,
            path: '${folder.path}/pack.mkh',
            connectTimeout: connectTimeout,
            chunkTimeout: chunkTimeout,
            cancelled: () => _cancelled,
            onBytes: (n) => _progress(n, total),
          );
          await install(folder, part, entry);
          _set(ImagePackState(installedVersion: entry.version));
          return;
        } catch (e) {
          if (!again ||
              _cancelled ||
              downloadFailureOf(e) != DownloadFailure.other) {
            rethrow;
          }
          // The host may have replaced the file that failed (a takedown
          // deletes the old pack): read the manifest again, and go on if it
          // names another one.
          _client?.close();
          // The check can take a minute: Stop does not wait for it.
          await Future.any<Object?>([refresh.checkNow(), stopped.future]);
          final next = offered;
          if (_cancelled || next == null || next.sha256 == entry.sha256) {
            rethrow;
          }
          // A clearly larger pack, or one of unknown size, waits for a tap on
          // a button that names its size.
          final size = next.bytes;
          if (size == null || approved == null || size > approved * 1.1) {
            rethrow;
          }
          entry = next;
          // A file of the old entry that downloaded but did not install.
          if (part != null && part.existsSync()) part.deleteSync();
          part = null;
        }
      }
    } catch (e) {
      // A checked file that could not be installed is of no use.
      try {
        if (part != null && part.existsSync()) part.deleteSync();
      } catch (_) {
        // The next download checks it again.
      }
      _set(
        ImagePackState(
          installedVersion: value.installedVersion,
          errorText: _cancelled ? null : () => downloadFailedText,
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

  /// Stops a running download and deletes its part file. The old pack stays.
  void cancel() {
    if (!value.downloading) return;
    _cancelled = true;
    if (!_stopped.isCompleted) _stopped.complete();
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
      _set(value.copyWith(errorText: () => removeFailedText));
    }
  }
}
