import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mukihylly/data/collection_file.dart';
import 'package:mukihylly/data/collection_store.dart';

/// The disk of a [CollectionStore] in memory, so its own swap runs to the end
/// inside the fake clock of a widget test. The swap waits for [moved]: true
/// when it is done, false when it broke off, an error when nothing changed.
class MemorySwap extends CollectionFile {
  MemorySwap() : super(() async => Directory.systemTemp);

  final Completer<bool> moved = Completer<bool>();

  @override
  Future<void> write(String text) async {}

  @override
  Future<File> freeSetAside() async => _MemoryFile('out', '');

  @override
  Future<bool> restore(
    File aside, {
    required File to,
    DateTime? undoAt,
    bool byUndo = false,
  }) => moved.future;

  /// [state] as a collection an Undo can bring back.
  static SetAsideCollection aside(CollectionState state) => SetAsideCollection(
    _MemoryFile('aside', CollectionStore.encode(state)),
    state,
    DateTime(2026, 12, 22),
    until: DateTime(2027, 1, 21),
  );
}

class _MemoryFile implements File {
  const _MemoryFile(this.path, this._text);

  @override
  final String path;
  final String _text;

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async => _text;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
