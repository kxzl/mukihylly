import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/folder_copy.dart';
import 'package:mukihylly/data/photo_picker.dart';
import 'package:mukihylly/strings.dart';

/// The photo picker on Android (the tests run as on Android): the app's own
/// channel, which fetches off the main thread, not the plugin.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = ChannelFolderCopy.defaultChannel;
  final calls = <(String, Object?)>[];
  tearDown(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, null);
  });

  void answers(Map<String, Object?> by) =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add((call.method, call.arguments));
        final answer = by[call.method];
        if (answer is Exception) throw answer;
        return answer;
      });

  test('a chosen photo is fetched into the cache, and that is told', () async {
    final told = <bool>[];
    void note() => told.add(fetchingPhoto.value);
    fetchingPhoto.addListener(note);
    addTearDown(() => fetchingPhoto.removeListener(note));
    answers({'openPhoto': 'content://a/1', 'copyIn': '/cache/u/photo'});

    expect((await pickGalleryPhoto())!.path, '/cache/u/photo');

    expect([for (final c in calls) c.$1], ['openPhoto', 'copyIn']);
    expect(calls.last.$2, {'uri': 'content://a/1', 'name': 'photo'});
    expect(told, [true, false]);
  });

  test('of two fetches the first to end does not end the other', () async {
    final copies = [Completer<String>(), Completer<String>()];
    var next = 0;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async =>
          call.method == 'openPhoto' ? 'content://a' : copies[next++].future,
    );
    final first = pickGalleryPhoto();
    final second = pickGalleryPhoto();
    await pumpEventQueue();
    copies[0].complete('/cache/u/photo');
    await first;
    expect(fetchingPhoto.value, isTrue);
    copies[1].complete('/cache/v/photo');
    await second;
    expect(fetchingPhoto.value, isFalse);
  });

  test('a closed picker gives no photo', () async {
    answers({'openPhoto': null});
    expect(await pickGalleryPhoto(), isNull);
    expect(calls, hasLength(1));
  });

  /// What the user is told when the picker ends with [by].
  Future<String> told(Map<String, Object?> by) async {
    answers(by);
    try {
      await pickGalleryPhoto();
      return 'nothing';
    } catch (e) {
      return photoPickProblem(e);
    }
  }

  test('what went wrong is told apart', () async {
    for (final (code, words) in [
      ('full', Strings.phoneFull),
      ('stalled', Strings.photoStalled),
      ('failed', Strings.photoStalled),
      ('lost', Strings.photoStalled),
    ]) {
      expect(
        await told({
          'openPhoto': 'content://a/1',
          'copyIn': PlatformException(code: code),
        }),
        words,
        reason: code,
      );
      expect(fetchingPhoto.value, isFalse);
    }
    expect(
      await told({'openPhoto': PlatformException(code: 'failed')}),
      Strings.scanGalleryFailed,
    );
  });
}
