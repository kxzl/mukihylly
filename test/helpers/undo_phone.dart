import 'dart:convert';
import 'dart:io';

import 'package:mukihylly/data/backup_service.dart';
import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';
import 'package:mukihylly/data/pack_file.dart';

/// The document of a collection of owned mugs, each with a note and the photo
/// `photos/<id>.webp`.
String documentOf(List<String> ids, {bool photos = true}) => jsonEncode({
  'schema': 2,
  'entries': {
    for (final id in ids)
      id: {
        'mark': 'owned',
        'added': '2026-12-01',
        'note': 'note of $id',
        if (photos) 'photo': 'photos/$id.webp',
        if (photos) 'photoAt': 1,
      },
  },
  'settings': <String, Object?>{},
});

/// A phone with a clock and a disk, for tests of bringing copies back.
class UndoPhone {
  final Directory root = Directory.systemTemp.createTempSync('undo_phone');
  late final Directory docs = Directory('${root.path}/docs')..createSync();
  DateTime now = DateTime(2026, 12, 22, 10);

  void dispose() => root.deleteSync(recursive: true);

  void put(String path, String text) => File('${docs.path}/$path')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  /// Mugs [ids] with the photos `<id> of mine`.
  void seed(List<String> ids, {String? refs}) {
    put('user_data.json', documentOf(ids));
    for (final id in ids) {
      put('photos/$id.webp', '$id of mine');
    }
    if (refs != null) put('personal_refs.bin', refs);
  }

  /// Every file by its path.
  Map<String, String> tree() => {
    for (final f in docs.listSync(recursive: true).whereType<File>())
      f.path.substring(docs.path.length + 1): utf8.decode(
        f.readAsBytesSync(),
        allowMalformed: true,
      ),
  };

  /// A start of the app.
  Future<(CollectionStore, BackupService)> open() async {
    // Made here, so a [FailingDisk] sees what is done with it.
    final documents = Directory(docs.path);
    final store = CollectionStore(
      file: CollectionFile(() async => documents),
      saveDelay: const Duration(days: 1),
      retryDelay: const Duration(days: 1),
      now: () => now,
    );
    await BackupService.recoverImport(documents);
    await store.load();
    return (
      store,
      BackupService(
        store: store,
        documents: () async => documents,
        temp: () async => Directory('${root.path}/temp'),
        run: <T>(job) async => job(),
      ),
    );
  }

  /// Opens the app every 5 days until [end], and on that day.
  Future<void> useUntil(DateTime end) async {
    while (now.isBefore(end)) {
      final next = now.add(const Duration(days: 5));
      now = next.isBefore(end) ? next : end;
      (await open()).$1.dispose();
    }
  }

  /// A saved copy with the photos `<id> of <name>`.
  Future<File> copy(
    String name,
    List<String> ids, {
    String? refs,
    bool photos = true,
  }) async {
    final pack = File('${root.path}/$name.mkh');
    final writer = PackWriter()
      ..addBytes(
        'collection.json',
        utf8.encode(documentOf(ids, photos: photos)),
      );
    if (photos) {
      for (final id in ids) {
        writer.addBytes('photos/$id.webp', '$id of $name'.codeUnits);
      }
    }
    if (refs != null) writer.addBytes('refs.bin', refs.codeUnits);
    await writer.writeTo(pack);
    return pack;
  }

  Future<SetAsideCollection> bringBack(BackupService s, File copy) async =>
      s.apply(await s.inspect(copy));
}
