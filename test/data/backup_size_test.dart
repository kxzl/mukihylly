import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/backup_size.dart';

void main() {
  late Directory docs;
  setUp(() => docs = Directory.systemTemp.createTempSync('backup_size'));
  tearDown(() => docs.deleteSync(recursive: true));

  void photo(String name, int bytes) {
    final dir = Directory('${docs.path}/photos')..createSync(recursive: true);
    File('${dir.path}/$name').writeAsBytesSync(List.filled(bytes, 1));
  }

  test('an empty phone is zero', () async {
    final size = await BackupSize.measure(docs);

    expect(size.bytes, 0);
    expect(size.photos, 0);
    expect(size.large, isFalse);
  });

  test(
    'counts user_data.json and the photos, not the downloaded folders',
    () async {
      File('${docs.path}/user_data.json').writeAsStringSync('x' * 1000);
      photo('a.webp', 20000);
      photo('b.png', 215000);
      Directory('${docs.path}/image_pack').createSync();
      File('${docs.path}/image_pack/pack.bin')
          .writeAsBytesSync(List.filled(9999999, 0));
      Directory('${docs.path}/catalog').createSync();
      File('${docs.path}/catalog/c.json').writeAsStringSync('y' * 5000);

      final size = await BackupSize.measure(docs);

      expect(size.bytes, 1000 + 20000 + 215000);
      expect(size.photos, 2);
      expect(size.legacyPhotos, 1, reason: 'the PNG is the old larger format');
    },
  );

  test('counts what a set-aside collection holds as space', () async {
    File('${docs.path}/set_aside/photos.bad/a.webp')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(List.filled(20000, 1));

    final size = await BackupSize.measure(docs);

    expect(size.bytes, 20000);
    expect(size.photos, 0);
  });

  test('warns above 20 MB, well under the 25 MB Auto Backup limit', () async {
    photo('big.png', BackupSize.warnBytes);
    expect((await BackupSize.measure(docs)).large, isFalse);
    photo('one-more.png', 1);

    final size = await BackupSize.measure(docs);

    expect(size.large, isTrue);
    expect(BackupSize.warnBytes, lessThan(BackupSize.autoBackupLimit));
    expect(size.legacyPhotos, 2);
  });

  test('a folder that does not exist gives zero, not an error', () async {
    final size = await BackupSize.measure(Directory('${docs.path}/nowhere'));

    expect(size.bytes, 0);
  });
}
