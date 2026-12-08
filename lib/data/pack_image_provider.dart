import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'pack_file.dart';

/// Reads the bytes of one pack entry by name.
typedef PackEntryReader = Future<Uint8List> Function(
  PackReader reader,
  String name,
);

Future<Uint8List> _readFromPack(PackReader reader, String name) =>
    reader.readBytes(name);

/// An image that is one entry of the open image pack. The bytes are read with
/// async file I/O (nothing runs on the UI thread but the call) and decoded by
/// the engine at the size [ResizeImage] asks for, so `MugImage` never decodes a
/// full-size picture for a small box. A failed read or decode is an image
/// error, which `MugImage` turns into the placeholder.
///
/// Two providers for the same reader and name are equal, so the image cache
/// serves the second one. A new reader (a new pack) gives new keys.
@immutable
class PackImageProvider extends ImageProvider<PackImageProvider> {
  const PackImageProvider(
    this.reader,
    this.name, {
    this.read = _readFromPack,
    this.scale = 1,
  });

  final PackReader reader;

  /// The entry name, from the catalog `image` field.
  final String name;

  /// How the entry is read. Tests pass one that counts.
  final PackEntryReader read;
  final double scale;

  @override
  Future<PackImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<PackImageProvider>(this);

  @override
  ImageStreamCompleter loadImage(
    PackImageProvider key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _load(key, decode),
    scale: key.scale,
    debugLabel: 'pack:${key.name}',
  );

  Future<ui.Codec> _load(
    PackImageProvider key,
    ImageDecoderCallback decode,
  ) async {
    final bytes = await key.read(key.reader, key.name);
    if (bytes.isEmpty) {
      throw StateError('Pack entry ${key.name} is empty');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) =>
      other is PackImageProvider &&
      identical(other.reader, reader) &&
      other.name == name &&
      other.scale == scale;

  @override
  int get hashCode => Object.hash(identityHashCode(reader), name, scale);

  @override
  String toString() => 'PackImageProvider($name)';
}
