// A picture picked through Gallery keeps its EXIF data (the place too) in the
// picker's copy, so the copy goes. Nothing else is ever deleted.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/picked_files.dart';

const _id = '0a1b2c3d-1111-2222-3333-444455556666';

void main() {
  late Directory root, cache;

  setUp(() {
    root = Directory.systemTemp.createTempSync('picked');
    cache = Directory('${root.path}/cache')..createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  File make(String path) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync('x');

  test('a picked copy goes, with its folder', () async {
    final copy = make('cache/$_id/holiday.jpg');
    await deletePickedCopy(copy, cache: cache);
    expect(copy.parent.existsSync(), isFalse);
    expect(cache.existsSync(), isTrue);
  });

  test('any other file stays', () async {
    final files = [
      make('own/$_id/photo.jpg'), // not in the cache
      make('cache/export.mkh'), // no folder of a picker
      make('cache/share_plus/export.mkh'),
      make('cache/deeper/$_id/photo.jpg'),
    ];
    final linked = make('own/linked.jpg');
    Link('${cache.path}/$_id').createSync(linked.parent.path);
    for (final file in [...files, File('${cache.path}/$_id/linked.jpg')]) {
      await deletePickedCopy(file, cache: cache);
    }
    await sweepPickedCopies(cache: cache);
    for (final file in [...files, linked]) {
      expect(file.existsSync(), isTrue, reason: file.path);
    }
  });

  test('the start removes what earlier runs left', () async {
    final left = make('cache/$_id/old.jpg');
    final other = make('cache/export.mkh');
    await sweepPickedCopies(cache: cache);
    expect(left.parent.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
  });
}
