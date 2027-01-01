import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/clean_photo.dart';

import '../helpers/test_jpeg.dart';

const _channel = MethodChannel('no.slob.mukihylly/clean_photo');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory cache;
  late File source;
  late List<MethodCall> calls;

  /// What the phone's side does.
  void phone(Future<Object?> Function(File out) answer) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) {
          calls.add(call);
          return answer(File((call.arguments as Map)['outPath'] as String));
        });
  }

  /// A phone that writes [bytes] as the copy.
  void writes(Uint8List bytes) => phone((out) async {
    out.writeAsBytesSync(bytes);
    return {'width': 2000, 'height': 1500};
  });

  List<FileSystemEntity> left() {
    final folder = Directory('${cache.path}/clean_photo');
    return folder.existsSync() ? folder.listSync(recursive: true) : [];
  }

  Future<CleanPhotoRefused> refusal() async {
    try {
      await cleanPhoto(source, cache: cache);
    } on CleanPhotoRefused catch (e) {
      return e;
    }
    fail('a copy was made');
  }

  setUp(() {
    nativeCleaning = true;
    calls = [];
    final root = Directory.systemTemp.createTempSync('clean_photo_test');
    cache = Directory('${root.path}/cache')..createSync();
    source = File('${root.path}/Home Street 1.jpg')..writeAsStringSync('x');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  tearDown(() {
    nativeCleaning = Platform.isAndroid;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('a clean copy is returned, in the cache, under another name', () async {
    writes(jpeg(extra: icc));
    final photo = await cleanPhoto(source, cache: cache);
    expect((photo.bytes, photo.width, photo.height), (100000, 2000, 1500));
    expect(photo.file.path, startsWith('${cache.path}/clean_photo/'));
    expect(photo.file.path, isNot(contains('Home')));
    expect(photo.file.existsSync(), isTrue);
    expect(calls.single.method, 'clean');
    expect(calls.single.arguments, {
      'inPath': source.path,
      'outPath': photo.file.path,
      'maxSide': 4080,
      'minSide': 1500,
      'maxBytes': 8000000,
    });
    await photo.discard();
    expect(left(), isEmpty);
    expect(source.existsSync(), isTrue);
  });

  test('two copies have names of their own', () async {
    writes(jpeg());
    final one = await cleanPhoto(source, cache: cache);
    final two = await cleanPhoto(source, cache: cache);
    expect(one.file.path, isNot(two.file.path));
  });

  test('a copy with something hidden is refused and deleted', () async {
    writes(jpeg(extra: segment(0xe1, ascii('Exif\x00\x00'))));
    expect((await refusal()).problem, CleanPhotoProblem.notClean);
    expect(left(), isEmpty);
  });

  test('a copy outside the byte limits is refused and deleted', () async {
    for (final size in [99999, 8000001]) {
      writes(jpeg(size: size));
      expect((await refusal()).problem, CleanPhotoProblem.badSize);
      expect(left(), isEmpty);
    }
  });

  test('no file, although the phone said so', () async {
    phone((out) async => {'width': 2000, 'height': 1500});
    expect((await refusal()).problem, CleanPhotoProblem.unreadable);
    expect(left(), isEmpty);
  });

  test("the phone's errors, with no path in them", () async {
    final problems = {
      'too_small': CleanPhotoProblem.tooSmall,
      'too_large': CleanPhotoProblem.badSize,
      'failed': CleanPhotoProblem.unreadable,
      'bad_args': CleanPhotoProblem.unreadable,
    };
    for (final MapEntry(:key, :value) in problems.entries) {
      phone((out) async {
        File('${out.path}.part').writeAsStringSync('half');
        throw PlatformException(code: key, message: source.path);
      });
      final refused = await refusal();
      expect(refused.problem, value, reason: key);
      expect('$refused', isNot(contains('Home')));
      expect(left(), isEmpty, reason: key);
    }
  });

  test('a phone that never answers', () async {
    phone((out) {
      out.writeAsStringSync('half');
      return Completer<Object?>().future;
    });
    await expectLater(
      cleanPhoto(source, cache: cache, timeout: Duration.zero),
      throwsA(isA<CleanPhotoRefused>()),
    );
    expect(left(), isEmpty);
  });

  test('not on an iPhone: nothing is made', () async {
    nativeCleaning = false;
    writes(jpeg());
    expect((await refusal()).problem, CleanPhotoProblem.unsupported);
    expect(calls, isEmpty);
    expect(left(), isEmpty);
  });

  test('the start sweeps what an earlier run left', () async {
    writes(jpeg());
    await cleanPhoto(source, cache: cache);
    expect(left(), isNotEmpty);
    await sweepCleanPhotos(cache: cache);
    expect(left(), isEmpty);
    await sweepCleanPhotos(cache: cache); // nothing there: no error
  });
}
