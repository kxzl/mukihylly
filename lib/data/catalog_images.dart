import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../models/mug.dart';
import 'catalog_refresh.dart';
import 'image_pack_repository.dart';
import 'pack_file.dart';
import 'pack_image_provider.dart';

/// Opens a pack file. Tests pass one that counts.
typedef PackOpener = Future<PackReader> Function(File file);

/// Decides where the picture of a mug comes from (`docs/SPEC.md`, section 4,
/// Catalog images).
///
/// Order for one mug: the user's own photo, if there is one; else the pack
/// entry named by the mug's `image`, if the pack is on the phone and the
/// manifest kill switch is not on; else null, which shows the placeholder.
/// The kill switch hides catalog images only, never the user's own photos. The
/// flag comes from the stored manifest (`CatalogRefresh`), so it holds with no
/// network and after a restart, and no catalog image is read while it is off.
/// When it turns back on, the pictures return with no new download.
///
/// The pack is opened once, as a reader that reads only its header. Entries are
/// read one at a time, when a built tile asks for its picture.
class CatalogImages extends ChangeNotifier {
  CatalogImages({
    required this.pack,
    required this.refresh,
    this.open = PackReader.open,
    this.readEntry,
  }) {
    pack.addListener(_sync);
    refresh.addListener(_sync);
    _sync();
  }

  final ImagePackRepository pack;
  final CatalogRefresh refresh;
  final PackOpener open;

  /// How an entry is read, or null for the pack's own way.
  final PackEntryReader? readEntry;

  PackReader? _reader;

  /// Goes up each time pictures open after a download in this run of the app,
  /// never for the pack that was there at start: a mug on screen then fades
  /// from its drawing to its picture.
  int get arrivals => _arrivals;
  int _arrivals = 0;
  bool _expected = false;

  /// The version `_reader` was opened for, or the version that failed to
  /// open, so a corrupt pack is tried once and not on every change.
  int? _triedVersion;
  bool _opening = false;
  bool _disposed = false;

  /// True while catalog pictures are shown: the manifest has been read and its
  /// kill switch is off, and a readable pack is open.
  bool get active => _active && _reader != null;

  bool get _active => refresh.restored && refresh.imagesEnabled;

  @override
  void dispose() {
    _disposed = true;
    pack.removeListener(_sync);
    refresh.removeListener(_sync);
    super.dispose();
  }

  /// The picture of [mug]: [own] (the user's photo) if given, else the catalog
  /// picture, else null. Cheap: it reads nothing.
  ImageProvider? forMug(Mug mug, {ImageProvider? own}) {
    if (own != null) return own;
    final name = mug.image;
    final reader = _reader;
    if (name == null || reader == null || !_active) return null;
    if (!reader.contains(name)) return null;
    final read = readEntry;
    return read == null
        ? PackImageProvider(reader, name)
        : PackImageProvider(reader, name, read: read);
  }

  /// True when the catalog picture of [mug] is a baked paper cut-out (its pack
  /// entry carries `cutout`): `MugImage` then draws it bare, with no print
  /// card. False when there is no picture, as for [forMug]. Cheap: it reads
  /// nothing. The user's own photo is not asked here (see `MugPicture`).
  bool isCutout(Mug mug) {
    final name = mug.image;
    final reader = _reader;
    if (name == null || reader == null || !_active) return false;
    return reader.isCutout(name);
  }

  /// Where the foot of [mug]'s picture is when it is cut close to the china
  /// (`PackEntry.foot`), else null, also when there is no picture.
  MugFoot? footOf(Mug mug) {
    final name = mug.image;
    final reader = _reader;
    if (name == null || reader == null || !_active) return null;
    return reader.footOf(name);
  }

  /// The name to show with [mug]'s catalog picture, `""` for "a collector",
  /// or null for no line. Only the pack entry that is drawn says that the
  /// picture is a collector's photo: the catalog updates by itself and the pack
  /// does not, so its name may belong to a newer picture. Where the two differ
  /// (a name changed or taken back), no name is shown until the new pack is
  /// here.
  String? creditOf(Mug mug) {
    final name = mug.image;
    final reader = _reader;
    if (name == null || reader == null || !_active) return null;
    return shownCredit(reader.creditOf(name), mug.photoCredit);
  }

  /// [creditOf] from what the pack entry and the catalog say.
  static String? shownCredit(String? inPack, String? inCatalog) {
    if (inPack == null) return null;
    return inPack == inCatalog ? inPack : '';
  }

  /// Follows the pack and the kill switch: opens the reader for the stored
  /// version, or drops it when the pack is gone or the switch is on.
  void _sync() {
    if (_disposed) return;
    final version = pack.value.installedVersion;
    if (pack.value.downloading) {
      _expected = true;
    } else if (version == null) {
      _expected = false;
    }
    final wanted = version != null && _active;
    if (!wanted) {
      final had = _reader != null;
      _reader = null;
      // A pack that comes back, or the switch turning on again, is opened
      // anew with no download.
      _triedVersion = null;
      if (had) notifyListeners();
      return;
    }
    if (_reader != null && _triedVersion != version) {
      // A new pack file is being put in place: offsets of the old header must
      // not read it.
      _reader = null;
      notifyListeners();
    }
    if (_triedVersion == version || _opening) return;
    _openFor(version);
  }

  Future<void> _openFor(int version) async {
    _opening = true;
    PackReader? reader;
    try {
      final file = await pack.packFile();
      if (file != null) reader = await open(file);
    } catch (_) {
      // A corrupt or unreadable pack: every mug shows the placeholder.
      reader = null;
    }
    _opening = false;
    if (_disposed) return;
    _triedVersion = version;
    _reader = reader;
    if (reader != null && _expected && !pack.value.downloading) {
      _expected = false;
      _arrivals++;
    }
    notifyListeners();
    // The version or the switch may have changed while the file was opened.
    _sync();
  }
}
