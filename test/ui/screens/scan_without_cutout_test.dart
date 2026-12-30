import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/cutout_note.dart';
import 'package:mukihylly/data/frame_analyzer.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/screens/find_screen.dart';

import '../../helpers/fake_segmenter.dart';
import '../../helpers/wait_for.dart';
import 'scan_live_test.dart' as live;
import 'scan_screen_test.dart' as base;

/// The camera page on a phone without Google Play services, or where the
/// cut-out does not come: it goes on with the square under the outline.

/// A segmenter that answers [answer]; null never answers.
class _Phone extends FakeSegmenter implements CheckableSegmenter {
  _Phone(this.answer);

  SegmenterState? answer;
  int checks = 0;
  final _never = Completer<SegmenterState>();

  /// Ends a check that hangs.
  void answerNow(SegmenterState state) => _never.complete(answer = state);

  @override
  Future<SegmenterState> check() async {
    checks++;
    return answer ?? await _never.future;
  }
}

/// Leaves the page and lets the limit of a check still hanging run out.
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(moduleCheckLimit);
}

final Finder byName = find.byKey(const ValueKey('scan-find'));

MatchResult scores(double first, double second, {bool personal = false}) =>
    MatchResult(
      top: [
        MatchCandidate(
          'alpha',
          first,
          personal: personal,
          catalogScore: personal ? 0.5 : null,
        ),
        MatchCandidate('beta', second),
      ],
      autoAdd: false,
    );

FrameOutcome square(MatchResult r) =>
    FrameMatched(const FrameTimings(), r, live.boxCrop);

void main() {
  tearDown(() => L10n.setLanguage('en'));

  Future<live.Rig> open(
    WidgetTester tester,
    _Phone phone, {
    FrameOutcome? look,
    String language = 'en',
    base.ScriptedMatcher? matcher,
    Future<File?> Function()? pickPhoto,
  }) => live.openLive(
    tester,
    [live.always(look ?? const FrameEmpty(FrameTimings(), 'none'))],
    segmenter: phone,
    scripted: true,
    language: language,
    matcher: matcher,
    pickPhoto: pickPhoto,
  );

  for (final language in L10n.supported) {
    testWidgets(
      'no Google Play services: the camera works at once ($language)',
      (tester) async {
        final rig = await open(
          tester,
          _Phone(SegmenterState.unavailable),
          language: language,
        );
        expect(rig.analyzer.withoutCutout, isTrue);
        expect(rig.camera.streaming, isTrue);
        expect(find.text(Strings.scanHintFill), findsOneWidget);
        expect(find.text(Strings.scanGettingReady), findsNothing);
        expect(base.shutter, findsOneWidget);
        expect(base.gallery, findsOneWidget);
        expect(byName, findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(byName);
        await tester.pumpAndSettle();
        expect(find.byType(FindScreen), findsOneWidget);
      },
    );
  }

  testWidgets('an ordinary phone never leaves the cut-out', (tester) async {
    final phone = _Phone(SegmenterState.ready);
    final rig = await open(tester, phone);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 5));
      await rig.feed(tester, 1200);
      expect(rig.analyzer.withoutCutout, isFalse);
    }
    expect(phone.checks, 1, reason: 'asked once, then left alone');
    expect(find.text(Strings.scanHint), findsOneWidget);
    expect(byName, findsNothing);
    await base.shoot(tester);
    expect(rig.pipeline.made, 1);
    expect(rig.pipeline.squares, isEmpty);
    expect(File('${rig.docs.path}/no_cutout').existsSync(), isFalse);
  });

  testWidgets('an ordinary phone whose check hangs keeps its cut-outs', (
    tester,
  ) async {
    final rig = await open(
      tester,
      _Phone(null),
      look: live.matched(base.unsure(['alpha', 'beta'])),
    );
    await rig.feed(tester, 800);
    await tester.pump(const Duration(seconds: 40));
    expect(rig.analyzer.withoutCutout, isFalse);
    expect(rig.camera.streaming, isTrue);
    expect(find.text(Strings.scanGettingReady), findsNothing);
    await close(tester);
  });

  testWidgets('a check that never ends: on without after half a minute, and '
      'over to the cut-out when it answers', (tester) async {
    final phone = _Phone(null);
    final rig = await open(tester, phone);
    await tester.pump(const Duration(seconds: 25));
    expect(rig.analyzer.withoutCutout, isFalse);
    await tester.pump(const Duration(seconds: 6));
    expect(rig.analyzer.withoutCutout, isTrue);
    expect(byName, findsOneWidget);
    expect(phone.checks, 2, reason: 'the first was given up');
    phone.answerNow(SegmenterState.ready);
    await tester.pumpAndSettle();
    expect(rig.analyzer.withoutCutout, isFalse);
    expect(byName, findsNothing);
  });

  testWidgets('cuts that hang do not end in "close the app"', (tester) async {
    final rig = await open(
      tester,
      _Phone(null),
      look: const FrameFailed(FrameTimings(), 'cut timed out'),
    );
    await rig.feed(tester, 1700);
    expect(find.text(Strings.scanLiveBroken), findsNothing);
    expect(rig.analyzer.withoutCutout, isTrue);
    await close(tester);
  });

  testWidgets('an error that passes: the phone is asked again', (tester) async {
    final phone = _Phone(SegmenterState.unavailable);
    final rig = await open(tester, phone);
    expect(rig.analyzer.withoutCutout, isTrue);
    phone.answer = SegmenterState.ready;
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(rig.analyzer.withoutCutout, isFalse);
    expect(find.text(Strings.scanHint), findsOneWidget);
  });

  testWidgets('one look that finds no cut-out on an ordinary phone does not '
      'last', (tester) async {
    final phone = _Phone(SegmenterState.ready);
    final rig = await open(
      tester,
      phone,
      look: const FrameUnavailable(FrameTimings()),
    );
    expect(rig.analyzer.withoutCutout, isFalse);
    await rig.feed(tester, 800);
    expect(rig.analyzer.withoutCutout, isTrue);
    await tester.pump(const Duration(seconds: 16));
    expect(rig.analyzer.withoutCutout, isFalse);
  });

  testWidgets('time away from the page does not count', (tester) async {
    final phone = _Phone(SegmenterState.downloading);
    final rig = await open(tester, phone);
    void to(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pump(const Duration(seconds: 20));
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      to(s);
    }
    await tester.pump(const Duration(minutes: 5));
    expect(rig.analyzer.withoutCutout, isFalse);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      to(s);
    }
    await tester.pump(const Duration(seconds: 20));
    expect(rig.analyzer.withoutCutout, isFalse);
    await tester.pump(const Duration(seconds: 11));
    expect(rig.analyzer.withoutCutout, isTrue);
  });

  testWidgets('the next visit waits three seconds, and the note goes when the '
      'cut-out is there', (tester) async {
    final phone = _Phone(SegmenterState.downloading);
    final rig = await open(tester, phone);
    final note = File('${rig.docs.path}/no_cutout');
    await tester.pump(const Duration(seconds: 31));
    await pumpUntil(tester, note.existsSync, reason: 'the note');
    await tester.tap(find.text(Strings.captureClose));
    await tester.pumpAndSettle();

    rig.analyzer.withoutCutout = false;
    await base.openScan(tester);
    // The note is read from the disk.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(find.text(Strings.scanGettingReady), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(rig.analyzer.withoutCutout, isTrue);

    phone.answer = SegmenterState.ready;
    await tester.pump(const Duration(seconds: 4));
    expect(rig.analyzer.withoutCutout, isFalse);
    await pumpUntil(tester, () => !note.existsSync(), reason: 'no note');
  });

  test('the note never throws', () async {
    final note = CutoutNote(Directory('/nonexistent/documents'));
    await note.set();
    expect(await note.isSet(), isFalse);
    await note.clear();
  });

  group('without the cut-out', () {
    testWidgets('a live look shows the strip, and the own photo is kept as it '
        'is', (tester) async {
      final rig = await open(
        tester,
        _Phone(SegmenterState.unavailable),
        look: square(live.strict('alpha')),
      );
      await rig.feed(tester, 1200);
      expect(live.strip, findsOneWidget);
      expect(rig.store.value.isOwned('alpha'), isFalse);
      await live.addOwn(tester, 'alpha');
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the photo',
      );
      expect(rig.store.value.entryOf('alpha')!.photoCutout, isFalse);
      expect(rig.pipeline.livePhotos, hasLength(1));
      expect(rig.pipeline.baked, 0);
      expect(find.text(Strings.scanOwnPhotoFailed), findsNothing);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('a strip that is open stays when the cut-out arrives, and its '
        'photo is what it is', (tester) async {
      final phone = _Phone(SegmenterState.unavailable);
      final rig = await open(tester, phone, look: square(live.strict('alpha')));
      await rig.feed(tester, 1200);
      phone.answer = SegmenterState.ready;
      await tester.pump(const Duration(seconds: 16));
      expect(rig.analyzer.withoutCutout, isFalse);
      expect(live.strip, findsOneWidget);
      await live.addOwn(tester, 'alpha');
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the photo',
      );
      expect(rig.store.value.entryOf('alpha')!.photoCutout, isFalse);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('a shot is looked at under the outline, no cut is tried', (
      tester,
    ) async {
      final rig = await open(tester, _Phone(SegmenterState.unavailable));
      await base.shoot(tester);
      expect(rig.pipeline.squares, [true]);
      expect(rig.pipeline.made, 0);
      expect(rig.matcher.lastBytes, rig.pipeline.square);
      expect(base.sheet, findsOneWidget);
      await tester.tap(live.ownToggle);
      await tester.pump();
      await tester.tap(base.choice('alpha'));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the photo',
      );
      expect(rig.store.value.entryOf('alpha')!.photoCutout, isFalse);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('a photo that finds the cut-out missing is still looked at', (
      tester,
    ) async {
      final rig = await live.openLive(tester, [
        live.always(const FrameEmpty(FrameTimings(), 'none')),
      ]);
      rig.pipeline.result = const PhotoUnavailable();
      await base.shoot(tester);
      expect(rig.pipeline.squares, [true]);
      expect(base.sheet, findsOneWidget);
    });

    testWidgets('a photo still being cut when the wait ends does not bring the '
        'wait back', (tester) async {
      final rig = await open(
        tester,
        _Phone(SegmenterState.downloading),
        pickPhoto: () async => File('picked.jpg'),
      );
      await tester.pump(const Duration(seconds: 28));
      rig.pipeline
        ..result = const PhotoUnavailable(downloading: true)
        ..hold = Completer<void>();
      await tester.tap(base.gallery);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(rig.analyzer.withoutCutout, isTrue);
      rig.pipeline.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanGettingReady), findsNothing);
      expect(rig.pipeline.squares, [false]);
      expect(base.sheet, findsOneWidget);
      await tester.tap(base.none);
      await tester.pump(const Duration(seconds: 12));
    });

    for (final (state, learns) in [
      // Google Play may still bring the cut-out.
      (SegmenterState.downloading, false),
      (null, false),
      // No Google Play services: the square is all there will be.
      (SegmenterState.unavailable, true),
    ]) {
      testWidgets('a look without the cut-out is learned only where no cut-out '
          'can come ($state)', (tester) async {
        final learner = live.Learner();
        final rig = await open(
          tester,
          _Phone(state),
          matcher: learner,
          look: square(live.withLook(live.strict('alpha'))),
        );
        await tester.pump(const Duration(seconds: 31));
        await rig.feed(tester, 1200);
        await live.pick(tester, rig, 'alpha');
        expect(learner.log, learns ? ['learn alpha'] : isEmpty);
        await tester.pump(const Duration(seconds: 12));
        await close(tester);
      });
    }

    // [sure]: the app is sure of the first mug. It shows only in what a pick of
    // another one drops (an own reference).
    for (final (name, result, sure, list) in [
      ('0.59 names no mug', scores(0.59, 0.3), false, false),
      ('0.70 gives the list', scores(0.70, 0.3), false, true),
      (
        '0.79 but near the next gives the list',
        scores(0.79, 0.77),
        false,
        true,
      ),
      ('0.79 and ahead gives the list', scores(0.79, 0.74), true, true),
      // Enough for a cut-out (0.82 and 0.15 ahead), not for a square.
      (
        'an own reference at 0.90 is not sure',
        scores(0.90, 0.6, personal: true),
        false,
        true,
      ),
      (
        'an own reference at 0.93 is sure',
        scores(0.93, 0.6, personal: true),
        true,
        true,
      ),
    ]) {
      testWidgets('a photo: $name', (tester) async {
        final learner = live.Learner();
        learner.answers[0] = live.withLook(result);
        final rig = await open(
          tester,
          _Phone(SegmenterState.unavailable),
          matcher: learner,
          pickPhoto: () async => File('picked.jpg'),
        );
        await tester.tap(base.gallery);
        await tester.pumpAndSettle();
        expect(rig.pipeline.squares, [false]);
        expect(base.sheet, list ? findsOneWidget : findsNothing);
        expect(
          find.text(Strings.scanNoMatch),
          list ? findsNothing : findsOneWidget,
        );
        if (!list) {
          expect(byName, findsOneWidget);
        } else {
          await tester.tap(base.choice('beta'));
          await tester.pump();
          await pumpUntil(
            tester,
            () => rig.store.value.isOwned('beta'),
            reason: 'the add',
          );
          final personal = result.top.first.personal;
          expect(learner.log, sure && personal ? ['forget alpha'] : isEmpty);
        }
        await tester.pump(const Duration(seconds: 9));
      });
    }

    testWidgets('a look like no mug says how to hold it, and rests', (
      tester,
    ) async {
      final rig = await open(
        tester,
        _Phone(SegmenterState.unavailable),
        look: square(scores(0.4, 0.39)),
      );
      await rig.feed(tester, 30000);
      expect(find.text(Strings.scanHintFill), findsOneWidget);
      expect(find.text(Strings.scanSearching), findsNothing);
      expect(rig.analyzer.calls, lessThanOrEqualTo(14));
    });

    testWidgets('the likely mugs take the place of Find by name', (
      tester,
    ) async {
      final rig = await open(
        tester,
        _Phone(SegmenterState.unavailable),
        look: square(scores(0.7, 0.69)),
      );
      await rig.feed(tester, 3000);
      expect(live.strip, findsOneWidget);
      expect(live.search, findsOneWidget);
      expect(byName, findsNothing);
    });
  });

  testWidgets('a camera that cannot recognise mugs has Find by name', (
    tester,
  ) async {
    final rig = await live.openLive(tester, [
      live.always(const FrameFailed(FrameTimings(), 'no model')),
    ]);
    expect(byName, findsNothing);
    await rig.feed(tester, 4000);
    expect(find.text(Strings.scanLiveBroken), findsOneWidget);
    expect(byName, findsOneWidget);
    await tester.tap(byName);
    await tester.pumpAndSettle();
    expect(find.byType(FindScreen), findsOneWidget);
  });
}
