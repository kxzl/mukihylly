import 'dart:io';

import '../data/collection_file.dart';

/// A collection file that lives in memory, for the web preview: a browser has
/// no documents folder. Nothing is written to disk and nothing survives a
/// reload.
class MemoryCollectionFile extends CollectionFile {
  MemoryCollectionFile() : super(_noFolder);

  static Future<Directory> _noFolder() =>
      Future.error(UnsupportedError('The preview has no documents folder.'));

  String? _text;

  @override
  Future<String?> read() async => _text;

  @override
  Future<void> write(String text) async => _text = text;

  @override
  Future<bool> keepBad({DateTime? at}) async {
    _text = null;
    return true;
  }
}
