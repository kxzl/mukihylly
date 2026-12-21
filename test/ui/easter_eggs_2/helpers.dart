import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/catalog_cache.dart';
import 'package:mukihylly/data/catalog_refresh.dart';
import 'package:mukihylly/data/catalog_repository.dart';

/// A refresh whose stored sponsors list holds [names] (none: no file), restored
/// the way the app does at start.
Future<CatalogRefresh> refreshWithSponsors(
  WidgetTester tester,
  List<String>? names,
) async {
  final temp = Directory.systemTemp.createTempSync('sponsors_eggs');
  addTearDown(() => temp.deleteSync(recursive: true));
  final cache = CatalogCache(() async => temp);
  final refresh = CatalogRefresh(
    repository: CatalogRepository(
      cache: cache,
      loadBundled: () async => Uint8List(0),
    ),
    manifestUrl: '',
  );
  addTearDown(refresh.dispose);
  await tester.runAsync(() async {
    if (names != null) {
      await cache.writeSponsors(
        Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'schema': 1,
              'sponsors': [
                for (final n in names) {'name': n},
              ],
            }),
          ),
        ),
      );
    }
    await refresh.restore();
  });
  return refresh;
}
