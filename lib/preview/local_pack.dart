import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;

import '../data/catalog_images.dart';
import '../data/pack_file.dart' show MugFoot, parseMugFoot;
import '../models/mug.dart';

/// One picture of the preview's local pack.
typedef LocalPackEntry = ({String name, bool cutout, MugFoot? foot});

/// Preview only (`?pack=local`): gives the sample mugs the pictures of a pack
/// folder served next to the page, `localpack/index.json` and the files it
/// names (written by `tools/photos/cutout.py bake`). Ignores the real pack and
/// the kill switch. The pictures are not of the sample mugs: only the look
/// counts, so the first entries go to the mugs in catalog order, one each.
/// Every fifth mug gets none, to see the pencil placeholder beside them.
class LocalPackImages extends CatalogImages {
  LocalPackImages({
    required super.pack,
    required super.refresh,
    required this.byMug,
    required this.base,
  });

  /// Entry name, cut-out flag and foot by mug id.
  final Map<String, LocalPackEntry> byMug;

  /// The folder the pictures are served from.
  final Uri base;

  /// Reads `<base>/index.json` and deals its entries out to [mugIds]. Null when
  /// there is no index, so the preview runs on as before.
  static Future<Map<String, LocalPackEntry>?> deal(
    Uri base,
    List<String> mugIds,
  ) async {
    final http.Response res;
    try {
      res = await http.get(base.resolve('index.json'));
    } catch (_) {
      return null;
    }
    if (res.statusCode != 200) return null;
    final json = jsonDecode(utf8.decode(res.bodyBytes));
    final list = json is Map ? json['entries'] : null;
    if (list is! List) return null;
    final entries = [
      for (final e in list)
        if (e is Map && e['name'] is String)
          (
            name: e['name'] as String,
            cutout: e['cutout'] == true,
            foot: parseMugFoot(e['foot']),
          ),
    ];
    if (entries.isEmpty) return null;
    final out = <String, LocalPackEntry>{};
    var next = 0;
    for (var i = 0; i < mugIds.length; i++) {
      if (i % 5 == 4) continue;
      out[mugIds[i]] = entries[next++ % entries.length];
    }
    return out;
  }

  @override
  bool get active => true;

  @override
  ImageProvider? forMug(Mug mug, {ImageProvider? own}) {
    if (own != null) return own;
    final entry = byMug[mug.id];
    return entry == null
        ? null
        : NetworkImage(base.resolve(entry.name).toString());
  }

  @override
  bool isCutout(Mug mug) => byMug[mug.id]?.cutout ?? false;

  /// The local pictures are nobody's: never the real pack's names under them.
  @override
  String? creditOf(Mug mug) => null;

  @override
  MugFoot? footOf(Mug mug) => byMug[mug.id]?.foot;
}
