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
import 'recognition_state.dart';
import 'tflite_mug_matcher.dart';
import 'vector_file.dart';

/// The quick scan files on the phone (`docs/SPEC.md`, section 6): the model
/// and the catalog vectors the manifest names, kept in
/// `<documents>/recognition/` where [TfliteMugMatcher] reads them. A download
/// is checked (size, SHA-256, and that the vectors were made with this model)
/// before it replaces anything, and a failure leaves the old files in place.
///
/// The user starts the first download and any model update (about 25 MB). The
/// small vector file follows the catalog by itself: when a refresh brings a new
/// catalog and the phone already has both files, only the vectors are fetched.
/// The running scanner is made again when the files change (`MatcherHost`).
class RecognitionRepository extends ValueNotifier<RecognitionState> {
  RecognitionRepository({
    required this.documents,
    required this.refresh,
    this.newClient = http.Client.new,
    this.connectTimeout = const Duration(seconds: 15),
    this.chunkTimeout = const Duration(seconds: 20),
  }) : super(const RecognitionState()) {
    refresh.addListener(_onRefresh);
  }

  /// The repository the app uses.
  factory RecognitionRepository.fromConfig(CatalogRefresh refresh) =>
      RecognitionRepository(
        documents: getApplicationDocumentsDirectory,
        refresh: refresh,
      );

  static const String _record = 'recognition.json';

  final Future<Directory> Function() documents;

  /// Gives the manifest and the address the files are relative to.
  final CatalogRefresh refresh;
  final http.Client Function() newClient;
  final Duration connectTimeout;
  final Duration chunkTimeout;

  bool _disposed = false;
  http.Client? _client;
  bool _cancelled = false;
  int _lastStep = -1;
  Future<void>? _running;

  @override
  void dispose() {
    _disposed = true;
    refresh.removeListener(_onRefresh);
    _client?.close();
    super.dispose();
  }

  void _set(RecognitionState state) {
    if (!_disposed) value = state;
  }

  Future<Directory> _folder() async =>
      Directory('${(await documents()).path}/${TfliteMugMatcher.folder}');

  /// Reads what is on the phone. Never throws. Half-done downloads of an
  /// earlier run are deleted.
  Future<void> restore() async {
    try {
      final folder = await _folder();
      if (folder.existsSync()) {
        for (final f in folder.listSync()) {
          if (f is File && f.path.endsWith('.tmp')) f.deleteSync();
        }
      }
      final model = File('${folder.path}/${TfliteMugMatcher.modelFile}');
      final vectors = File('${folder.path}/${TfliteMugMatcher.vectorsFile}');
      Map<String, dynamic> record = const {};
      try {
        final json = jsonDecode(
          utf8.decode(await File('${folder.path}/$_record').readAsBytes()),
        );
        if (json is Map<String, dynamic>) record = json;
      } catch (_) {
        // No record: the files, if any, were put there by hand.
      }
      final hasModel = model.existsSync();
      final hasVectors = vectors.existsSync();
      _set(
        RecognitionState(
          hasModel: hasModel,
          hasVectors: hasVectors,
          modelSha: hasModel ? _text(record['model']) : null,
          vectorsSha: hasVectors ? _text(record['vectors']) : null,
          modelBytes: hasModel ? await model.length() : null,
          vectorsBytes: hasVectors ? await vectors.length() : null,
        ),
      );
    } catch (_) {
      _set(const RecognitionState());
    }
  }

  static String? _text(Object? v) => v is String ? v : null;

  /// A refresh that ends with a catalog that is current: bring the vectors
  /// along when only they are out of date.
  void _onRefresh() {
    final phase = refresh.state.phase;
    if (phase != RefreshPhase.updated && phase != RefreshPhase.upToDate) return;
    final m = refresh.manifest;
    final vectors = m?.vectors;
    final model = m?.model;
    final s = value;
    if (vectors == null || model == null || s.downloading || !s.installed) {
      return;
    }
    if (s.vectorsStale(vectors) && !s.modelStale(model)) download();
  }

  /// Downloads what the manifest names and the phone does not have. Does
  /// nothing if a download runs or the manifest names no files. Never throws:
  /// a failure ends up in [RecognitionState.error], temp files are deleted and
  /// the old files stay.
  Future<void> download() =>
      _running ??= _download().whenComplete(() => _running = null);

  Future<void> _download() async {
    final vectorsEntry = refresh.manifest?.vectors;
    final modelEntry = refresh.manifest?.model;
    if (vectorsEntry == null || modelEntry == null) return;
    final before = value;
    final wantModel = before.modelStale(modelEntry);
    final wantVectors = before.vectorsStale(vectorsEntry);
    if (!wantModel && !wantVectors) return;
    _cancelled = false;
    final sizes = [
      if (wantModel) modelEntry.bytes,
      if (wantVectors) vectorsEntry.bytes,
    ];
    final total = sizes.contains(null)
        ? null
        : sizes.fold<int>(0, (a, b) => a + b!);
    _set(
      RecognitionState(
        hasModel: before.hasModel,
        hasVectors: before.hasVectors,
        modelSha: before.modelSha,
        vectorsSha: before.vectorsSha,
        modelBytes: before.modelBytes,
        vectorsBytes: before.vectorsBytes,
        downloading: true,
        total: total,
      ),
    );
    final tmps = <File>[];
    try {
      final folder = await _folder();
      await folder.create(recursive: true);
      final client = _client = newClient();
      var done = 0;
      _lastStep = -1;
      Future<File> fetch(ManifestFile entry, String name) async {
        final tmp = File('${folder.path}/$name.tmp');
        tmps.add(tmp);
        final got = await _fetch(client, entry, tmp, (n) {
          _progress(done + n, total);
        });
        done += got;
        return tmp;
      }

      final modelTmp = wantModel
          ? await fetch(modelEntry, TfliteMugMatcher.modelFile)
          : null;
      final vectorsTmp = wantVectors
          ? await fetch(vectorsEntry, TfliteMugMatcher.vectorsFile)
          : null;
      // The vectors must have been made with the model that will be there.
      final modelFile =
          modelTmp ?? File('${folder.path}/${TfliteMugMatcher.modelFile}');
      final vectorsFile =
          vectorsTmp ?? File('${folder.path}/${TfliteMugMatcher.vectorsFile}');
      await _checkPair(
        vectorsFile,
        modelFile,
        modelSha: modelTmp == null ? before.modelSha : modelEntry.sha256,
      );
      final modelLength = await modelFile.length();
      final vectorsLength = await vectorsFile.length();
      if (modelTmp != null) {
        await modelTmp.rename('${folder.path}/${TfliteMugMatcher.modelFile}');
      }
      if (vectorsTmp != null) {
        await vectorsTmp.rename(
          '${folder.path}/${TfliteMugMatcher.vectorsFile}',
        );
      }
      final modelSha = modelTmp != null ? modelEntry.sha256 : before.modelSha;
      final vectorsSha = vectorsTmp != null
          ? vectorsEntry.sha256
          : before.vectorsSha;
      await _writeRecord(folder, modelSha, vectorsSha);
      _set(
        RecognitionState(
          hasModel: true,
          hasVectors: true,
          modelSha: modelSha,
          vectorsSha: vectorsSha,
          modelBytes: modelLength,
          vectorsBytes: vectorsLength,
        ),
      );
    } catch (e) {
      for (final t in tmps) {
        try {
          if (t.existsSync()) t.deleteSync();
        } catch (_) {
          // Next start deletes it.
        }
      }
      _set(
        RecognitionState(
          hasModel: before.hasModel,
          hasVectors: before.hasVectors,
          modelSha: before.modelSha,
          vectorsSha: before.vectorsSha,
          modelBytes: before.modelBytes,
          vectorsBytes: before.vectorsBytes,
          error: _cancelled ? null : Strings.quickScanDownloadFailed,
          failure: _cancelled ? null : downloadFailureOf(e),
        ),
      );
    } finally {
      _client?.close();
      _client = null;
    }
  }

  /// Streams one file into [tmp], checking size and SHA-256 against [entry].
  /// Returns its length. [onBytes] gets the bytes of this file so far.
  Future<int> _fetch(
    http.Client client,
    ManifestFile entry,
    File tmp,
    void Function(int) onBytes,
  ) async {
    final uri = refresh.resolveUrl(entry.url);
    final sink = tmp.openWrite();
    try {
      final digest = _DigestSink();
      final hasher = sha256.startChunkedConversion(digest);
      final response = await client
          .send(http.Request('GET', uri))
          .timeout(connectTimeout);
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}', uri);
      }
      var received = 0;
      final expected = entry.bytes;
      await for (final chunk in response.stream.timeout(chunkTimeout)) {
        if (_cancelled) throw const _Cancelled();
        received += chunk.length;
        if (expected != null && received > expected) {
          throw const FormatException('File is larger than the manifest says');
        }
        sink.add(chunk);
        hasher.add(chunk);
        await sink.flush();
        onBytes(received);
      }
      if (_cancelled) throw const _Cancelled();
      hasher.close();
      await sink.close();
      if (expected != null && received != expected) {
        throw const FormatException('File is shorter than the manifest says');
      }
      if (digest.value.toString() != entry.sha256) {
        throw const FormatException('File hash does not match');
      }
      return received;
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {
        // The download already failed; this is the error that counts.
      }
      rethrow;
    }
  }

  /// Throws unless [vectors] says it was made with the model in [model].
  Future<void> _checkPair(
    File vectors,
    File model, {
    required String? modelSha,
  }) async {
    final raf = await vectors.open();
    final Uint8List head;
    try {
      head = await raf.read(512);
    } finally {
      await raf.close();
    }
    final header = VectorFile.parseHeader(head);
    if (header.modelBytes != await model.length()) {
      throw const FormatException('Vectors were made with another model');
    }
    if (modelSha != null) {
      final first8 = [
        for (final b in header.modelSha8) b.toRadixString(16).padLeft(2, '0'),
      ].join();
      if (!modelSha.startsWith(first8)) {
        throw const FormatException('Vectors were made with another model');
      }
    }
  }

  Future<void> _writeRecord(
    Directory folder,
    String? modelSha,
    String? vectorsSha,
  ) async {
    final part = File('${folder.path}/$_record.part');
    await part.writeAsString(
      jsonEncode({'model': modelSha, 'vectors': vectorsSha}),
      flush: true,
    );
    await part.rename('${folder.path}/$_record');
  }

  void _progress(int received, int? total) {
    final step = total != null && total > 0
        ? received * 100 ~/ total
        : received ~/ (256 * 1024);
    if (step == _lastStep) return;
    _lastStep = step;
    _set(value.copyWith(received: received));
  }

  /// Stops a running download and deletes its temp files. Old files stay.
  void cancel() {
    if (!value.downloading) return;
    _cancelled = true;
    _client?.close();
  }

  /// Deletes both files and the record. A running download is stopped first.
  Future<void> remove() async {
    cancel();
    await _running;
    try {
      final folder = await _folder();
      if (folder.existsSync()) await folder.delete(recursive: true);
      _set(const RecognitionState());
    } catch (_) {
      _set(value.copyWith(error: Strings.quickScanRemoveFailed));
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
