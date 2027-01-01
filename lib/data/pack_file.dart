import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// The pack file format (`docs/SPEC.md`, section 6): the 4 bytes `MKHP`, a
// 4-byte big-endian header length, a UTF-8 JSON header
// `{"entries":[{"name":"...","offset":0,"length":0}]}`, then the bytes of all
// entries one after another. `offset` counts from the start of the data. An
// entry may carry `"cutout":true`: its picture is already a paper cut-out with
// its own margin and shadow, which the app draws bare (`PackEntry.cutout`).
// With `"foot":[left,right,row]` too it is cut at the china, with no margin and
// no shadow, and the app draws the shadow under the foot (`PackEntry.foot`).
// An image pack entry whose picture is a collector's own photo carries
// `"credit":"<name>"` (`PackEntry.credit`): the name is part of the pack, so it
// cannot end up under another picture.
// An image pack entry whose picture is a collector's own photo carries
// `"credit":"<name>"` (`PackEntry.credit`): the name is part of the pack, so it
// cannot end up under another picture.
// The image pack and the backup file both use it. Plain `dart:io` only.

const List<int> _magic = [0x4d, 0x4b, 0x48, 0x50]; // MKHP

/// Bytes before the header: the magic and the header length.
const int _prefixLength = 8;

/// The largest header a reader accepts. A real header is a few kilobytes; this
/// stops a bad length from making the reader allocate gigabytes.
const int maxPackHeaderLength = 16 * 1024 * 1024;

/// Throws a [FormatException] unless [name] is a plain relative name: not
/// empty, no leading `/`, no backslash, no NUL, and no empty, `.` or `..` part.
/// A `/` between parts is allowed (`photos/vd-1998-lantern.png`).
void checkPackName(String name) {
  final bad =
      name.isEmpty ||
      name.startsWith('/') ||
      name.contains(r'\') ||
      name.contains('\u0000') ||
      name.split('/').any((p) => p.isEmpty || p == '.' || p == '..');
  if (bad) throw FormatException('Refused pack entry name', name);
}

/// Where the mug of a close-cut picture touches the shelf: the [left] and
/// [right] end of its foot and the [row] it stands on, as shares of the side of
/// the square picture.
typedef MugFoot = ({double left, double right, double row});

/// The side of a pack picture, in px: the unit of `foot` in the pack header.
const int packPictureSide = 512;

/// Reads `foot` of a pack entry. Null for a missing or senseless one: the
/// picture is then drawn as an older paper cut-out.
MugFoot? parseMugFoot(Object? raw) {
  if (raw is! List || raw.length != 3) return null;
  final px = [
    for (final v in raw)
      if (v is num && v >= 0 && v <= packPictureSide) v / packPictureSide,
  ];
  if (px.length != 3 || px[0] >= px[1]) return null;
  return (left: px[0], right: px[1], row: px[2]);
}

/// One entry of a pack: where its bytes are, counted from the start of the
/// data section.
class PackEntry {
  const PackEntry(
    this.name,
    this.offset,
    this.length, {
    this.cutout = false,
    this.foot,
    this.credit,
  });

  final String name;
  final int offset;
  final int length;

  /// True when the picture is a baked paper cut-out (transparent outside its
  /// paper margin, own shadow), drawn with no print card. Missing means false.
  final bool cutout;

  /// Set for a cut-out that is only the china (no paper margin, open handle,
  /// no shadow of its own): where it stands. Null for a paper cut-out.
  final MugFoot? foot;

  /// Set when the picture is a collector's own photo: the name to show with
  /// it, `""` when they gave none. Null: not a collector's photo.
  final String? credit;
}

/// Collects entries and writes them as one pack file.
class PackWriter {
  final List<_Source> _sources = [];
  final Set<String> _names = {};

  /// Adds an entry from [bytes]. Throws a [FormatException] for a refused or
  /// repeated [name]. [cutout] marks a baked paper cut-out (`PackEntry.cutout`),
  /// [credit] a collector's photo (`PackEntry.credit`).
  void addBytes(
    String name,
    List<int> bytes, {
    bool cutout = false,
    String? credit,
  }) => _add(_Source(name, bytes: bytes, cutout: cutout, credit: credit));

  /// Adds an entry from [file]. The file is read when [writeTo] runs, as a
  /// stream, so it is never held in memory whole. Throws a [FormatException]
  /// for a refused or repeated [name]. [cutout] marks a baked paper cut-out
  /// (`PackEntry.cutout`).
  void addFile(String name, File file, {bool cutout = false}) =>
      _add(_Source(name, file: file, cutout: cutout));

  void _add(_Source source) {
    checkPackName(source.name);
    if (!_names.add(source.name)) {
      throw FormatException('Repeated pack entry name', source.name);
    }
    _sources.add(source);
  }

  /// Writes the pack to [out] in one pass. It goes to a second file first,
  /// which is then renamed, so an interrupted write never leaves half a pack
  /// under the real name. Throws a [FileSystemException] if a source file
  /// changes size while it is written.
  Future<void> writeTo(File out) async {
    final lengths = [for (final s in _sources) await s.length()];
    final entries = <Map<String, Object?>>[];
    var offset = 0;
    for (var i = 0; i < _sources.length; i++) {
      entries.add({
        'name': _sources[i].name,
        'offset': offset,
        'length': lengths[i],
        // Written only when true: a pack with no cut-outs is the same bytes as
        // before the flag existed.
        if (_sources[i].cutout) 'cutout': true,
        'credit': ?_sources[i].credit,
      });
      offset += lengths[i];
    }
    final header = utf8.encode(jsonEncode({'entries': entries}));
    final prefix = ByteData(_prefixLength)..setUint32(4, header.length);
    for (var i = 0; i < 4; i++) {
      prefix.setUint8(i, _magic[i]);
    }

    await out.parent.create(recursive: true);
    final part = File('${out.path}.part');
    RandomAccessFile? raf;
    try {
      // Each write is awaited, so a full phone fails here with its own error.
      final open = raf = await part.open(mode: FileMode.write);
      await open.writeFrom(prefix.buffer.asUint8List());
      await open.writeFrom(header);
      for (var i = 0; i < _sources.length; i++) {
        await _sources[i].writeTo(open, lengths[i]);
      }
      await open.flush();
      await open.close();
      await part.rename(out.path);
    } catch (_) {
      try {
        await raf?.close();
      } catch (_) {
        // Already failed; the original error is the one to show.
      }
      if (part.existsSync()) part.deleteSync();
      rethrow;
    }
  }
}

class _Source {
  _Source(this.name, {this.bytes, this.file, this.cutout = false, this.credit});

  final String name;
  final bool cutout;
  final String? credit;
  final List<int>? bytes;
  final File? file;

  Future<int> length() async => bytes?.length ?? await file!.length();

  Future<void> writeTo(RandomAccessFile out, int expected) async {
    final bytes = this.bytes;
    if (bytes != null) {
      await out.writeFrom(bytes);
      return;
    }
    var seen = 0;
    await for (final chunk in file!.openRead()) {
      seen += chunk.length;
      if (seen > expected) break;
      await out.writeFrom(chunk);
    }
    if (seen != expected) {
      throw FileSystemException('File changed while it was packed', file!.path);
    }
  }
}

/// Reads a pack file without loading it whole: [open] reads only the header,
/// and [readBytes] or [openRead] touch only the bytes of one entry.
class PackReader {
  PackReader._(this._file, this._dataStart, this._entries);

  final File _file;
  final int _dataStart;
  final Map<String, PackEntry> _entries;

  /// How many entry bytes this reader has read from disk so far. It counts
  /// only entry data, not the header. Tests use it to show that reading one
  /// entry does not read the others.
  int bytesRead = 0;

  /// True when [file] begins as a pack does, however little of it there is: a
  /// file that [open] refuses is then a damaged pack, not another kind of file.
  static Future<bool> startsLikeOne(File file) async {
    final raf = await file.open();
    try {
      final start = await raf.read(_magic.length);
      for (var i = 0; i < start.length; i++) {
        if (start[i] != _magic[i]) return false;
      }
      return start.isNotEmpty;
    } finally {
      await raf.close();
    }
  }

  /// Opens [file] and checks its header and every entry range against the file
  /// length. Throws a [FormatException] for a bad magic, a cut-off file, a
  /// header longer than the file, an entry outside the file or a refused name.
  /// A file that cannot be opened at all throws a [FileSystemException].
  static Future<PackReader> open(File file) async {
    final total = await file.length();
    final raf = await file.open();
    try {
      final prefix = await raf.read(_prefixLength);
      if (prefix.length < _prefixLength) {
        throw const FormatException('Pack file is cut off');
      }
      for (var i = 0; i < 4; i++) {
        if (prefix[i] != _magic[i]) {
          throw const FormatException('Not a pack file (bad magic)');
        }
      }
      final headerLength = ByteData.sublistView(prefix).getUint32(4);
      if (headerLength > total - _prefixLength) {
        throw const FormatException('Pack header is longer than the file');
      }
      if (headerLength > maxPackHeaderLength) {
        throw const FormatException('Pack header is too large');
      }
      final headerBytes = await raf.read(headerLength);
      if (headerBytes.length < headerLength) {
        throw const FormatException('Pack file is cut off');
      }
      final dataStart = _prefixLength + headerLength;
      return PackReader._(
        file,
        dataStart,
        _parseHeader(headerBytes, total - dataStart),
      );
    } finally {
      await raf.close();
    }
  }

  static Map<String, PackEntry> _parseHeader(Uint8List bytes, int dataLength) {
    final Object? header;
    try {
      header = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const FormatException('Pack header is not valid JSON');
    }
    final list = header is Map ? header['entries'] : null;
    if (list is! List) {
      throw const FormatException('Pack header has no entry list');
    }
    final entries = <String, PackEntry>{};
    for (final raw in list) {
      if (raw is! Map) throw const FormatException('Bad pack entry');
      final name = raw['name'];
      final offset = raw['offset'];
      final length = raw['length'];
      if (name is! String || offset is! int || length is! int) {
        throw const FormatException('Bad pack entry');
      }
      checkPackName(name);
      if (offset < 0 || length < 0 || offset > dataLength - length) {
        throw FormatException('Pack entry is outside the file', name);
      }
      if (entries.containsKey(name)) {
        throw FormatException('Repeated pack entry name', name);
      }
      entries[name] = PackEntry(
        name,
        offset,
        length,
        cutout: raw['cutout'] == true,
        foot: parseMugFoot(raw['foot']),
        credit: switch (raw['credit']) {
          final String name => name,
          _ => null,
        },
      );
    }
    return entries;
  }

  /// The entries, in the order of the header.
  Iterable<PackEntry> get entries => _entries.values;

  /// The entry names, in the order of the header.
  List<String> get names => [for (final e in _entries.values) e.name];

  bool contains(String name) => _entries.containsKey(name);

  /// True when entry [name] is flagged as a baked paper cut-out. False for a
  /// plain entry and for a name that is not there.
  bool isCutout(String name) => _entries[name]?.cutout ?? false;

  /// Where the close-cut mug of entry [name] stands, or null (`PackEntry.foot`).
  MugFoot? footOf(String name) => _entries[name]?.foot;

  /// The credit of entry [name], or null (`PackEntry.credit`).
  String? creditOf(String name) => _entries[name]?.credit;

  /// The length of entry [name], or null if there is none.
  int? lengthOf(String name) => _entries[name]?.length;

  PackEntry _entry(String name) =>
      _entries[name] ?? (throw FormatException('No such pack entry', name));

  /// All the bytes of entry [name]. Throws a [FormatException] if there is no
  /// such entry or the file has been cut short since it was opened.
  Future<Uint8List> readBytes(String name) async {
    final entry = _entry(name);
    final out = Uint8List(entry.length);
    if (entry.length == 0) return out;
    final raf = await _file.open();
    try {
      await raf.setPosition(_dataStart + entry.offset);
      final got = await raf.readInto(out);
      bytesRead += got;
      if (got != entry.length) {
        throw FormatException('Pack file is cut off', name);
      }
    } finally {
      await raf.close();
    }
    return out;
  }

  /// The bytes of entry [name] as a stream, so a big entry never sits in
  /// memory whole. Throws a [FormatException] if there is no such entry.
  /// A file cut short since it was opened ends the stream with a
  /// [FormatException] error.
  Stream<List<int>> openRead(String name) async* {
    final entry = _entry(name);
    if (entry.length == 0) return;
    var seen = 0;
    final start = _dataStart + entry.offset;
    await for (final chunk in _file.openRead(start, start + entry.length)) {
      seen += chunk.length;
      bytesRead += chunk.length;
      yield chunk;
    }
    if (seen != entry.length) {
      throw FormatException('Pack file is cut off', name);
    }
  }
}
