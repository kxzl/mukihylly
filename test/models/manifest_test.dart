import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/manifest.dart';

final String hash = 'ab' * 32;

Map<String, dynamic> json({Object? flag = 'absent', Object? images}) => {
  'schema': 1,
  'version': 42,
  'updated': '2026-12-02',
  if (flag != 'absent') 'images_enabled': flag,
  'files': {
    'catalog': {'url': 'catalog.v42.json', 'sha256': hash},
    'images': ?images,
  },
  'something_new': 1,
};

void main() {
  test('reads the fields of the spec and ignores unknown ones', () {
    final manifest = Manifest.fromJson(
      json(
        images: {
          'url': 'images.v7.pack',
          'sha256': hash,
          'bytes': 6300000,
          'version': 7,
        },
      ),
    );

    expect(manifest.schema, 1);
    expect(manifest.version, 42);
    expect(manifest.updated, '2026-12-02');
    expect(manifest.imagesEnabled, isTrue);
    expect(manifest.catalog.url, 'catalog.v42.json');
    expect(manifest.catalog.sha256, hash);
    expect(manifest.catalog.bytes, isNull);
    expect(manifest.images!.url, 'images.v7.pack');
    expect(manifest.images!.bytes, 6300000);
    expect(manifest.images!.version, 7);
  });

  test('a missing images_enabled reads as true, false reads as false', () {
    expect(Manifest.fromJson(json()).imagesEnabled, isTrue);
    expect(Manifest.fromJson(json(flag: true)).imagesEnabled, isTrue);
    expect(Manifest.fromJson(json(flag: false)).imagesEnabled, isFalse);
    // A value that is not a bool does not switch images off.
    expect(Manifest.fromJson(json(flag: 'no')).imagesEnabled, isTrue);
    expect(Manifest.fromJson(json(flag: null)).imagesEnabled, isTrue);
  });

  test('a missing schema reads as 1 and another number is refused', () {
    final noSchema = json()..remove('schema');
    expect(Manifest.fromJson(noSchema).schema, 1);
    expect(
      () => Manifest.fromJson(json()..['schema'] = 2),
      throwsA(isA<UnsupportedManifestSchema>()),
    );
    expect(
      () => Manifest.fromJson(json()..['schema'] = '1'),
      throwsA(isA<UnsupportedManifestSchema>()),
    );
  });

  test('a missing or bad catalog entry is a FormatException', () {
    final bad = <Map<String, dynamic>>[
      {'schema': 1},
      {'files': 1},
      {'files': <String, dynamic>{}},
      {
        'files': {'catalog': <String, dynamic>{}},
      },
      {
        'files': {
          'catalog': {'url': 'c.json', 'sha256': 'abc'},
        },
      },
      {
        'files': {
          'catalog': {'url': '', 'sha256': hash},
        },
      },
      {
        'files': {
          'catalog': {'url': 'c.json', 'sha256': 5},
        },
      },
    ];
    for (final entry in bad) {
      expect(() => Manifest.fromJson(entry), throwsFormatException);
    }
  });

  test('a bad or version-less images entry reads as no image pack', () {
    expect(Manifest.fromJson(json(images: 'x')).images, isNull);
    expect(Manifest.fromJson(json(images: {'url': 'p'})).images, isNull);
    expect(
      Manifest.fromJson(json(images: {'url': 'p', 'sha256': hash})).images,
      isNull,
    );
    expect(
      Manifest.fromJson(
        json(images: {'url': 'p', 'sha256': hash, 'version': 1}),
      ).images,
      isNotNull,
    );
  });

  test('a hash in capitals is kept in lower case', () {
    final manifest = Manifest.fromJson({
      'files': {
        'catalog': {'url': 'c.json', 'sha256': hash.toUpperCase()},
      },
    });

    expect(manifest.catalog.sha256, hash);
    expect(manifest.version, 0);
    expect(manifest.updated, isNull);
  });

  test('toJson reads back the same', () {
    final first = Manifest.fromJson(
      json(
        flag: false,
        images: {'url': 'p', 'sha256': hash, 'bytes': 9, 'version': 3},
      ),
    );

    final again = Manifest.fromJson(first.toJson());

    expect(again.imagesEnabled, isFalse);
    expect(again.version, 42);
    expect(again.images!.bytes, 9);
    expect(again.images!.version, 3);
    expect(again.catalog.url, 'catalog.v42.json');
  });

  test('reads the scene pack entry; a bad or version-less one is absent', () {
    Manifest withScenes(Object? scenes) => Manifest.fromJson({
      'files': {
        'catalog': {'url': 'c.json', 'sha256': hash},
        'scenes': scenes,
      },
    });
    final good = withScenes({
      'url': 'scenes.0123456789ab.pack',
      'sha256': hash,
      'bytes': 8100000,
      'version': 2,
    }).scenes!;
    expect(good.url, 'scenes.0123456789ab.pack');
    expect(good.bytes, 8100000);
    expect(good.version, 2);
    expect(withScenes('x').scenes, isNull);
    expect(withScenes({'url': 'p', 'sha256': hash}).scenes, isNull);
    expect(
      withScenes({'url': 'p', 'sha256': 'nope', 'version': 1}).scenes,
      isNull,
    );
    final again = Manifest.fromJson(
      withScenes({'url': 'p', 'sha256': hash, 'version': 4}).toJson(),
    );
    expect(again.scenes!.version, 4);
  });

  test('unknown file entries next to the known ones are ignored', () {
    // What an app from before a new entry (like `scenes`) sees: the entries it
    // knows still read, the rest is skipped.
    final manifest = Manifest.fromJson({
      'schema': 1,
      'version': 9010,
      'files': {
        'catalog': {'url': 'c.json', 'sha256': hash},
        'images': {'url': 'i.pack', 'sha256': hash, 'version': 3},
        'some_future_pack': {'url': 'f.pack', 'sha256': hash, 'version': 1},
        'odd': 12,
      },
    });
    expect(manifest.version, 9010);
    expect(manifest.images!.version, 3);
    expect(manifest.toJson()['files'], isNot(contains('some_future_pack')));
  });
}
