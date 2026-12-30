import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/matcher_host.dart';
import 'package:mukihylly/data/recognition_state.dart';
import 'package:mukihylly/logic/mug_matcher.dart';

/// A matcher that answers when told to and counts what it is given.
class FakeInner implements MugMatcher, LearningMatcher {
  FakeInner(this.model);

  final String model;
  int matches = 0;
  bool disposed = false;
  Completer<void>? hold;
  final List<String> learned = [];

  /// The reference [forget] gives back.
  Float32List? dropped;
  Future<void> _queue = Future.value();

  @override
  Future<MatchResult> match(Uint8List cutout) {
    matches++;
    final done = _queue.then((_) async {
      await hold?.future;
      return MatchResult(
        top: [MatchCandidate(model, 1)],
        autoAdd: false,
        vector: Float32List(4),
      );
    });
    _queue = done;
    return done;
  }

  @override
  Future<void> learn(String mugId, Float32List vector) async =>
      learned.add(mugId);

  @override
  Future<void> unlearn(String mugId, Float32List vector) async =>
      learned.remove(mugId);

  @override
  Future<Float32List?> forget(String mugId, Float32List look) async {
    learned.remove(mugId);
    return dropped;
  }

  @override
  Future<void> dispose() async {
    // Like the real one: what it was given finishes first.
    await _queue;
    disposed = true;
  }
}

RecognitionState state(String sha, {bool downloading = false}) =>
    RecognitionState(
      hasModel: true,
      hasVectors: true,
      modelSha: 'model',
      vectorsSha: sha,
      downloading: downloading,
    );

void main() {
  late ValueNotifier<RecognitionState> files;
  late List<FakeInner> made;
  late String? next;
  late MatcherHost host;
  final picture = Uint8List(1);

  setUp(() {
    files = ValueNotifier(const RecognitionState());
    made = [];
    next = null;
    host = MatcherHost(
      files: files,
      modelOf: (m) => (m as FakeInner).model,
      load: () async {
        final model = next;
        if (model == null) return null;
        made.add(FakeInner(model));
        return made.last;
      },
    );
  });

  Future<void> change(RecognitionState s) async {
    files.value = s;
    await host.reload();
  }

  test('there is a matcher once the files are there, and none after they are '
      'removed', () async {
    expect(await host.reload(), isNull);
    await expectLater(host.match(picture), throwsA(isA<MatcherException>()));

    next = 'a';
    await change(state('v1'));
    expect(host.current.value, same(host));
    expect((await host.match(picture)).top.single.mugId, 'a');

    next = null;
    await change(const RecognitionState());
    expect(host.current.value, isNull);
    expect(made.single.disposed, isTrue);
  });

  test('a download that runs changes nothing, nor does the same state '
      'again', () async {
    next = 'a';
    await change(state('v1'));
    await change(state('v1', downloading: true));
    await change(state('v1'));
    expect(made, hasLength(1));
    expect(made.single.disposed, isFalse);
  });

  test('a swap lets a running match finish before the old one is '
      'freed', () async {
    next = 'a';
    await change(state('v1'));
    final old = made.single..hold = Completer();
    final running = host.match(picture);

    next = 'b';
    await change(state('v2'));
    expect(old.disposed, isFalse);
    expect((await host.match(picture)).top.single.mugId, 'b');

    old.hold!.complete();
    expect((await running).top.single.mugId, 'a');
    await pumpEventQueue();
    expect(old.disposed, isTrue);
  });

  test('a new vector file keeps learning; a new model drops a vector of the '
      'old one', () async {
    next = 'a';
    await change(state('v1'));
    final first = (await host.match(picture)).vector!;
    await change(state('v2'));
    await host.learn('mug', first);
    expect(made.last.learned, ['mug']);
    await host.forget('mug', first);
    expect(made.last.learned, isEmpty);

    next = 'b';
    await change(state('v3'));
    await host.learn('mug', first);
    // Before the unlearn, which would hide a vector that got in.
    expect(made.last.learned, isEmpty);
    await host.unlearn('mug', first);
    await host.learn('other', (await host.match(picture)).vector!);
    expect(made.last.learned, ['other']);
  });

  test('a dropped reference is of the model of the look it was nearest '
      'to', () async {
    next = 'a';
    await change(state('v1'));
    final look = (await host.match(picture)).vector!;
    final gone = Float32List(4);
    made.last.dropped = gone;
    expect(await host.forget('mug', look), same(gone));
    await host.learn('mug', gone);
    expect(made.last.learned, ['mug']);

    next = 'b';
    await change(state('v2'));
    await host.learn('mug', gone);
    expect(made.last.learned, isEmpty);
  });

  test('dispose frees the matcher and stops listening', () async {
    next = 'a';
    await change(state('v1'));
    await host.dispose();
    expect(made.single.disposed, isTrue);
    files.value = state('v2');
    await host.reload();
    expect(made, hasLength(1));
  });
}
