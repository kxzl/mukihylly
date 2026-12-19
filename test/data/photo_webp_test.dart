import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/photo_encoder.dart';
import 'package:mukihylly/data/photo_migrator.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/models/collection_entry.dart';

import '../helpers/fake_catalog.dart';

/// Answers with a fixed result and counts its calls.
class _FakeEncoder extends PhotoEncoder {
  _FakeEncoder(this.make);

  final Uint8List? Function(Uint8List png) make;
  int calls = 0;

  @override
  Future<Uint8List?> encodeWebp(Uint8List png) async {
    calls++;
    return make(png);
  }
}

/// A fake "WebP" a tenth of the PNG's length.
Uint8List? _tenth(Uint8List png) =>
    Uint8List.fromList(List.filled(png.length ~/ 10, 7));

Future<bool> _alwaysDecodes(Uint8List webp, Uint8List source) async => true;
Future<bool> _neverDecodes(Uint8List webp, Uint8List source) async => false;

/// A store whose "WebP" check passes for the fake bytes the encoders make.
PhotoStore _store(Directory docs, PhotoEncoder? enc) =>
    PhotoStore(docs, encoder: enc, verify: _alwaysDecodes);

CollectionEntry _owned(String photo, {bool cutout = false}) => CollectionEntry(
  mark: Mark.owned,
  added: DateTime.utc(2026, 1, 1),
  photo: photo,
  photoAt: 42,
  extra: cutout ? {CollectionEntry.photoCutoutKey: true} : const {},
);

void main() {
  late Directory docs;
  setUp(() => docs = Directory.systemTemp.createTempSync('webp'));
  tearDown(() => docs.deleteSync(recursive: true));

  Uint8List png([int n = 1000]) => Uint8List.fromList(List.filled(n, 1));

  group('PhotoStore.save', () {
    test('writes photos/<id>.webp when the encoder makes one', () async {
      final store = _store(docs, _FakeEncoder(_tenth));
      final path = await store.save('alpha', png());
      expect(path, 'photos/alpha.webp');
      expect(store.file(path).readAsBytesSync(), hasLength(100));
      expect(Directory('${docs.path}/photos').listSync().map((e) => e.path), [
        '${docs.path}/photos/alpha.webp',
      ], reason: 'no .part file is left');
    });

    test('keeps the PNG when the encoder declines', () async {
      final store = PhotoStore(docs, encoder: _FakeEncoder((_) => null));
      final path = await store.save('alpha', png());
      expect(path, 'photos/alpha.png');
      expect(store.file(path).readAsBytesSync(), hasLength(1000));
    });

    test('deleteOtherFormat removes the old PNG after a WebP retake', () async {
      final store = _store(docs, _FakeEncoder(_tenth));
      await PhotoStore(docs).save('alpha', png());
      final path = await store.save('alpha', png());
      expect(store.file('photos/alpha.png').existsSync(), isTrue);
      await store.deleteOtherFormat(path);
      expect(store.file('photos/alpha.png').existsSync(), isFalse);
      expect(store.file(path).existsSync(), isTrue);
      await store.deleteOtherFormat(path); // nothing left: no error
      await store.deleteOtherFormat('../x.png'); // not a photo path: ignored
    });

    test('delete removes the photo of either format', () async {
      final store = _store(docs, _FakeEncoder(_tenth));
      await PhotoStore(docs).save('alpha', png());
      await store.save('alpha', png());
      await store.delete('alpha');
      expect(Directory('${docs.path}/photos').listSync(), isEmpty);
    });

    test('both formats are canonical photo paths', () {
      expect(PhotoStore.isCanonicalPath('photos/a-1.webp'), isTrue);
      expect(PhotoStore.isCanonicalPath('photos/a-1.png'), isTrue);
      expect(PhotoStore.isCanonicalPath('photos/A.webp'), isFalse);
      expect(PhotoStore.isCanonicalPath('photos/a.jpg'), isFalse);
      expect(CollectionEntry.isPhotoPath('photos/a.webp'), isTrue);
      expect(CollectionEntry.isPhotoPath('photos/../a.webp'), isFalse);
    });
  });

  group('PhotoStore.convertToWebp', () {
    test('returns the new path and leaves the PNG', () async {
      final store = _store(docs, _FakeEncoder(_tenth));
      await PhotoStore(docs).save('alpha', png());
      final path = await store.convertToWebp('photos/alpha.png');
      expect(path, 'photos/alpha.webp');
      expect(store.file('photos/alpha.png').existsSync(), isTrue);
      expect(store.file(path!).readAsBytesSync(), hasLength(100));
    });

    test('refuses a result that does not decode, or is not smaller', () async {
      await PhotoStore(docs).save('alpha', png());
      final bad = PhotoStore(
        docs,
        encoder: _FakeEncoder(_tenth),
        verify: _neverDecodes,
      );
      expect(await bad.convertToWebp('photos/alpha.png'), isNull);
      final big = _store(docs, _FakeEncoder((p) => Uint8List(p.length)));
      expect(await big.convertToWebp('photos/alpha.png'), isNull);
      expect(File('${docs.path}/photos/alpha.webp').existsSync(), isFalse);
    });

    test(
      'does nothing without an encoder, for a missing file or a webp',
      () async {
        await PhotoStore(docs).save('alpha', png());
        expect(
          await PhotoStore(docs).convertToWebp('photos/alpha.png'),
          isNull,
        );
        final store = _store(docs, _FakeEncoder(_tenth));
        expect(await store.convertToWebp('photos/gone.png'), isNull);
        expect(await store.convertToWebp('photos/alpha.webp'), isNull);
      },
    );
  });

  group('PhotoMigrator', () {
    Future<void> seed(String id) => PhotoStore(docs).save(id, png());

    test(
      'moves every PNG photo to WebP, keeping time and cut-out flag',
      () async {
        await seed('alpha');
        await seed('beta');
        final store = fakeCollection(
          entries: {
            'alpha': _owned('photos/alpha.png', cutout: true),
            'beta': _owned('photos/beta.png'),
            'gamma': CollectionEntry(
              mark: Mark.owned,
              added: DateTime.utc(2026),
            ),
          },
        );
        final photos = _store(docs, _FakeEncoder(_tenth));
        final moved = await PhotoMigrator(
          collection: store,
          photos: photos,
        ).run();
        expect(moved, 2);
        final alpha = store.value.entries['alpha']!;
        expect(alpha.photo, 'photos/alpha.webp');
        expect(alpha.photoAt, 42);
        expect(alpha.photoCutout, isTrue);
        expect(store.value.entries['beta']!.photo, 'photos/beta.webp');
        expect(
          Directory('${docs.path}/photos')
              .listSync()
              .map((e) => e.uri.pathSegments.last)
              .toList()
            ..sort(),
          ['alpha.webp', 'beta.webp'],
        );
      },
    );

    test('keeps the PNG and the entry when the WebP does not decode', () async {
      await seed('alpha');
      final store = fakeCollection(
        entries: {'alpha': _owned('photos/alpha.png')},
      );
      final moved = await PhotoMigrator(
        collection: store,
        photos: PhotoStore(
          docs,
          encoder: _FakeEncoder(_tenth),
          verify: _neverDecodes,
        ),
      ).run();
      expect(moved, 0);
      expect(store.value.entries['alpha']!.photo, 'photos/alpha.png');
      expect(File('${docs.path}/photos/alpha.png').existsSync(), isTrue);
      expect(File('${docs.path}/photos/alpha.webp').existsSync(), isFalse);
    });

    test('with no encoder nothing is read or changed', () async {
      await seed('alpha');
      final store = fakeCollection(
        entries: {'alpha': _owned('photos/alpha.png')},
      );
      expect(
        await PhotoMigrator(collection: store, photos: PhotoStore(docs)).run(),
        0,
      );
      expect(store.value.entries['alpha']!.photo, 'photos/alpha.png');
    });

    test('a photo retaken while converting is not touched', () async {
      await seed('alpha');
      final store = fakeCollection(
        entries: {'alpha': _owned('photos/alpha.png')},
      );
      // The encoder is the moment "in the middle": the user keeps a new photo.
      final enc = _FakeEncoder((p) {
        store.setPhoto('alpha', 'photos/alpha-new.png', at: 99);
        return _tenth(p);
      });
      final moved = await PhotoMigrator(
        collection: store,
        photos: _store(docs, enc),
      ).run();
      expect(moved, 0);
      expect(store.value.entries['alpha']!.photo, 'photos/alpha-new.png');
      expect(File('${docs.path}/photos/alpha.png').existsSync(), isTrue);
      expect(File('${docs.path}/photos/alpha.webp').existsSync(), isFalse);
    });

    test(
      'a photo that is already WebP is skipped, and a second run is a no-op',
      () async {
        await seed('alpha');
        final store = fakeCollection(
          entries: {'alpha': _owned('photos/alpha.png')},
        );
        final enc = _FakeEncoder(_tenth);
        final m = PhotoMigrator(collection: store, photos: _store(docs, enc));
        expect(await m.run(), 1);
        expect(await m.run(), 0);
        expect(enc.calls, 1);
      },
    );
  });

  group('ChannelPhotoEncoder', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('test/photo_encoder');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('sends the PNG with quality 80 and returns the bytes', () async {
      MethodCall? seen;
      messenger.setMockMethodCallHandler(channel, (call) async {
        seen = call;
        return Uint8List.fromList([1, 2, 3]);
      });
      final out = await const ChannelPhotoEncoder(channel: channel)
          .encodeWebp(Uint8List.fromList([9]));
      expect(out, [1, 2, 3]);
      expect(seen!.method, 'encodeWebp');
      expect(seen!.arguments['quality'], 80);
      expect(seen!.arguments['png'], [9]);
    });

    test('an answer that never comes is null after the timeout', () async {
      messenger.setMockMethodCallHandler(
        channel,
        (_) => Completer<ByteData?>().future,
      );
      const enc = ChannelPhotoEncoder(
        channel: channel,
        timeout: Duration(milliseconds: 50),
      );
      expect(await enc.encodeWebp(Uint8List.fromList([9])), isNull);
      expect(const ChannelPhotoEncoder().timeout, const Duration(seconds: 20));
    });

    test(
      'is null when there is no channel, an error or an empty answer',
      () async {
        const enc = ChannelPhotoEncoder(channel: channel);
        final png = Uint8List.fromList([9]);
        expect(await enc.encodeWebp(png), isNull); // nothing registered
        messenger.setMockMethodCallHandler(
          channel,
          (_) async => throw PlatformException(code: 'x'),
        );
        expect(await enc.encodeWebp(png), isNull);
        messenger.setMockMethodCallHandler(channel, (_) async => Uint8List(0));
        expect(await enc.encodeWebp(png), isNull);
        messenger.setMockMethodCallHandler(channel, (_) async => null);
        expect(await enc.encodeWebp(png), isNull);
      },
    );
  });

  testWidgets('decodesAsImage is false for bytes that are not a picture', (
    tester,
  ) async {
    final ok = await tester.runAsync(
      () => decodesAsImage(
        Uint8List.fromList([1, 2, 3]),
        Uint8List.fromList([4]),
      ),
    );
    expect(ok, isFalse);
  });
}
