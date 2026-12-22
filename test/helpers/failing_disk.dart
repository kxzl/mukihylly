import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// How a [FailingDisk] fails.
enum DiskFailure {
  none,

  /// The app is killed before the change: nothing works after it.
  kill,

  /// Killed in the middle of a write: half of it is on the disk.
  killTorn,

  /// One change fails, the app goes on.
  error,

  /// One write fails half way, the app goes on.
  errorTorn,

  /// From here on every write that needs space fails.
  full,
}

/// Counts every change the code under test makes on disk, whatever makes it,
/// and fails at change number [at]. Use it with [run]. Only the `File` and
/// `Directory` calls the data layer makes are there; another one throws.
class FailingDisk {
  FailingDisk(this.how, this.at);

  final DiskFailure how;
  final int at;
  int _changes = 0;

  /// True once the app is killed.
  bool dead = false;

  /// True when change number [at] was reached.
  bool hit = false;

  /// The change it failed at.
  String? where;

  Future<T> run<T>(Future<T> Function() body) =>
      IOOverrides.runWithIOOverrides(body, _Overrides(this));

  Future<T> _change<T>(
    String what,
    Future<T> Function() real, {
    void Function()? torn,
    bool space = false,
  }) async {
    _look();
    final i = _changes++;
    final fails = how == DiskFailure.full
        ? space && i >= at
        : how != DiskFailure.none && i == at;
    if (!fails) return real();
    hit = true;
    where ??= what;
    if (how != DiskFailure.kill && how != DiskFailure.error) torn?.call();
    dead = how == DiskFailure.kill || how == DiskFailure.killTorn;
    throw FileSystemException(
      '$how at $what',
      null,
      how == DiskFailure.full ? const OSError('No space left', 28) : null,
    );
  }

  void _look() {
    if (dead) throw const FileSystemException('killed');
  }
}

final class _Overrides extends IOOverrides {
  _Overrides(this.disk);

  final FailingDisk disk;

  @override
  File createFile(String path) => _File(super.createFile(path), disk);

  @override
  Directory createDirectory(String path) =>
      _Directory(super.createDirectory(path), disk);
}

String _short(String path) => path.split('/').reversed.take(2).join(' in ');

class _File implements File {
  _File(this.real, this.disk);

  final File real;
  final FailingDisk disk;

  @override
  String get path => real.path;
  @override
  Uri get uri => real.uri;
  @override
  Directory get parent => _Directory(real.parent, disk);

  Future<T> _read<T>(Future<T> Function() job) async {
    disk._look();
    return job();
  }

  @override
  Future<bool> exists() => _read(real.exists);
  @override
  Future<Uint8List> readAsBytes() => _read(real.readAsBytes);
  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      _read(real.readAsString);
  @override
  Future<DateTime> lastModified() => _read(real.lastModified);
  @override
  Future<int> length() => _read(real.length);
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      _read(() => real.open(mode: mode));
  @override
  Stream<List<int>> openRead([int? start, int? end]) =>
      real.openRead(start, end);

  @override
  IOSink openWrite({
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
  }) => _Sink(this);

  @override
  Future<void> setLastModified(DateTime time) =>
      disk._change('touch ${_short(path)}', () => real.setLastModified(time));
  @override
  Future<File> rename(String to) => disk._change(
    'rename ${_short(path)} to ${_short(to)}',
    () async => _File(await real.rename(to), disk),
  );
  @override
  Future<File> copy(String to) => disk._change(
    'copy ${_short(path)}',
    () async => _File(await real.copy(to), disk),
    space: true,
    torn: () => Zone.root.run(() => File(to).writeAsStringSync('TORN')),
  );
  @override
  Future<File> writeAsString(
    String text, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) => writeAsBytes(encoding.encode(text), flush: flush);
  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) => disk._change(
    'write ${_short(path)}',
    () async => _File(await real.writeAsBytes(bytes, flush: flush), disk),
    space: true,
    torn: () => real.writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2)),
  );
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      disk._change('delete ${_short(path)}', real.delete);

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('File.${i.memberName}');
}

class _Sink implements IOSink {
  _Sink(this.file);

  final _File file;

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    final bytes = [await for (final chunk in stream) ...chunk];
    await file.writeAsBytes(bytes);
  }

  @override
  Future<void> close() async {}

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('IOSink.${i.memberName}');
}

class _Directory implements Directory {
  _Directory(this.real, this.disk);

  final Directory real;
  final FailingDisk disk;

  @override
  String get path => real.path;
  @override
  Uri get uri => real.uri;
  @override
  Directory get parent => _Directory(real.parent, disk);

  @override
  Future<bool> exists() async {
    disk._look();
    return real.exists();
  }

  @override
  Future<Directory> create({bool recursive = false}) async {
    if (await exists()) return this;
    return disk._change(
      'create ${_short(path)}',
      () async => _Directory(await real.create(recursive: recursive), disk),
      space: true,
    );
  }

  @override
  Future<Directory> rename(String to) => disk._change(
    'rename ${_short(path)} to ${_short(to)}',
    () async => _Directory(await real.rename(to), disk),
  );

  /// A folder is not deleted in one go: torn leaves half of its files.
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) => disk._change(
    'delete ${_short(path)}',
    () => real.delete(recursive: recursive),
    torn: () {
      final files = real.listSync();
      for (final f in files.take((files.length + 1) ~/ 2)) {
        f.deleteSync(recursive: true);
      }
    },
  );

  @override
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) async* {
    disk._look();
    await for (final e in real.list(recursive: recursive)) {
      yield switch (e) {
        File() => _File(e, disk),
        Directory() => _Directory(e, disk),
        _ => e,
      };
    }
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('Directory.${i.memberName}');
}
