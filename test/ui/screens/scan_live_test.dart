import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/frame_analyzer.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';

import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fixture_catalog.dart';
import '../../helpers/wait_for.dart';
import 'scan_screen_test.dart' as base;

/// A frame with detail in it (not flat): a tile pattern. [shift] moves the
/// pattern, which the steadiness check reads as motion.
CameraFrame frame(int atMs, {int shift = 0}) {
  final image = RgbaImage.blank(64, 64);
  for (var y = 0; y < 64; y++) {
    for (var x = 0; x < 64; x++) {
      final i = (y * 64 + x) * 4;
      final v = ((x + shift) ~/ 8 + y ~/ 8).isEven ? 40 : 220;
      image.pixels[i] = image.pixels[i + 1] = image.pixels[i + 2] = v;
      image.pixels[i + 3] = 255;
    }
  }
  return CameraFrame.rgba(image, atMs: atMs);
}

/// A plain frame: nothing in the outline.
CameraFrame flatFrame(int atMs) {
  final image = RgbaImage.blank(64, 64);
  for (var i = 0; i < image.pixels.length; i += 4) {
    image.pixels[i] = image.pixels[i + 1] = image.pixels[i + 2] = 240;
    image.pixels[i + 3] = 255;
  }
  return CameraFrame.rgba(image, atMs: atMs);
}

final RgbaImage cutout = (() {
  final image = RgbaImage.blank(8, 8);
  for (var i = 0; i < image.pixels.length; i += 4) {
    image.pixels.setRange(i, i + 4, const [200, 80, 60, 255]);
  }
  return image;
})();

FrameOutcome matched(MatchResult r) =>
    FrameMatched(const FrameTimings(), r, cutout);

/// An analyzer that answers from a script: each call takes the next entry (the
/// last one repeats). It counts calls and how many ran at once.
class ScriptedAnalyzer implements FrameAnalyzer {
  ScriptedAnalyzer(this.script);

  final List<FutureOr<FrameOutcome> Function()> script;
  int calls = 0;
  int running = 0;
  int peak = 0;
  bool disposed = false;

  @override
  Future<FrameOutcome> analyze(CameraFrame frame, FrameRegion region) async {
    final step = script[calls < script.length ? calls : script.length - 1];
    calls++;
    running++;
    peak = running > peak ? running : peak;
    try {
      return await step();
    } finally {
      running--;
    }
  }

  @override
  Future<void> dispose() async => disposed = true;
}

FutureOr<FrameOutcome> Function() always(FrameOutcome o) =>
    () => o;

class Rig {
  Rig(this.camera, this.analyzer, this.pipeline, this.store, this.docs);

  final FakeCameraGateway camera;
  final ScriptedAnalyzer analyzer;
  final FakePipeline pipeline;
  final dynamic store;
  final Directory docs;

  int _at = 0;

  /// Sends steady frames [step] ms apart until [ms] have passed, one pump
  /// after each so the screen's async work (analysis, setState) runs.
  Future<void> feed(WidgetTester tester, int ms, {int step = 400}) async {
    final end = _at + ms;
    while (_at < end) {
      _at += step;
      camera.emit(frame(_at));
      await tester.pump();
      await tester.pump();
    }
  }

  /// Like [feed] with frames of a plain, empty outline.
  Future<void> feedEmpty(WidgetTester tester, int ms, {int step = 400}) async {
    final end = _at + ms;
    while (_at < end) {
      _at += step;
      camera.emit(flatFrame(_at));
      await tester.pump();
      await tester.pump();
    }
  }
}

Future<Rig> openLive(
  WidgetTester tester,
  List<FutureOr<FrameOutcome> Function()> script, {
  bool autoAdd = false,
  Map<String, CollectionEntry>? entries,
}) async {
  final docs = Directory.systemTemp.createTempSync('scan-live');
  addTearDown(() => docs.deleteSync(recursive: true));
  final store = fakeCollection(
    entries: entries ?? {},
    settings: AppSettings(autoAddScans: autoAdd),
  );
  final camera = FakeCameraGateway();
  final analyzer = ScriptedAnalyzer(script);
  final pipeline = FakePipeline(result: PhotoReady(tinyPng(), cutout: true));
  tester.view
    ..physicalSize = const Size(822, 1782)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final matcher = base.ScriptedMatcher([base.sure('alpha')]);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: store,
      capture: CaptureServices(
        photos: PhotoStore(docs),
        pipeline: pipeline,
        camera: () => camera,
        frameAnalyzer: (_) => analyzer,
      ),
      matcher: matcher,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(base.open);
  await tester.pumpAndSettle();
  return Rig(camera, analyzer, pipeline, store, docs);
}

final Finder confirm = find.byKey(const ValueKey('scan-confirm'));
final Finder yes = find.byKey(const ValueKey('scan-confirm-yes'));
final Finder no = find.byKey(const ValueKey('scan-confirm-no'));
final Finder strip = find.byKey(const ValueKey('scan-strip'));
final Finder more = find.byKey(const ValueKey('scan-more'));

void main() {
  group('the live loop', () {
    testWidgets('starts the stream when the camera is ready, with the hint', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      expect(rig.camera.streaming, isTrue);
      expect(rig.camera.frameStarts, 1);
      expect(find.text(Strings.scanHint), findsOneWidget);
    });

    testWidgets('two sure frames in a row ask "Is this the right mug?"', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      // The first frame only starts the steadiness look.
      await rig.feed(tester, 800);
      expect(rig.analyzer.calls, greaterThanOrEqualTo(1));
      expect(confirm, findsNothing);
      await rig.feed(tester, 800);
      expect(confirm, findsOneWidget);
      expect(find.text(Strings.scanConfirmTitle), findsOneWidget);
      expect(find.text('Alpha Mug'), findsWidgets);
      // The stream stops while the card is open.
      expect(rig.camera.streaming, isFalse);
    });

    testWidgets('one sure frame does not ask or add', (tester) async {
      final rig = await openLive(tester, [
        always(matched(base.sure('alpha'))),
        always(matched(base.unsure(['alpha', 'beta']))),
      ]);
      await rig.feed(tester, 2400);
      expect(confirm, findsNothing);
      expect(rig.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('Yes adds the mug, keeps the cut-out as a baked photo', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the baked photo',
      );
      final entry = rig.store.value.entryOf('alpha')!;
      expect(entry.mark, Mark.owned);
      expect(entry.photoCutout, isTrue);
      expect(rig.pipeline.baked, 1);
      expect(confirm, findsNothing);
      expect(base.chip, findsOneWidget);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
      // The loop runs again.
      expect(rig.camera.streaming, isTrue);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('No opens the top 5 with "None of these", then it goes on', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      await rig.feed(tester, 1600);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing);
      expect(base.sheet, findsOneWidget);
      expect(base.choice('alpha'), findsOneWidget);
      expect(rig.camera.streaming, isFalse);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(base.sheet, findsNothing);
      expect(rig.store.value.entryOf('alpha'), isNull);
      expect(rig.camera.streaming, isTrue);
      expect(rig.camera.frameStarts, 2);
    });

    testWidgets('a mug picked in the sheet after No is added', (tester) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      await rig.feed(tester, 1600);
      await tester.tap(no);
      await tester.pumpAndSettle();
      await tester.tap(base.choice('alpha'));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the photo',
      );
      expect(rig.store.value.isOwned('alpha'), isTrue);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('the setting "Add sure matches automatically"', () {
    testWidgets('ON adds without the card, with Undo and the count', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(matched(base.sure('alpha'))),
      ], autoAdd: true);
      await rig.feed(tester, 1600);
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      await tester.pump();
      expect(confirm, findsNothing);
      expect(base.chip, findsOneWidget);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('OFF never adds by itself, however long the mug stays', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(rig.store.value.entryOf('alpha'), isNull);
    });
  });

  group('after an add', () {
    testWidgets('the same mug is not offered again while it stays', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      await rig.feed(tester, 1600);
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the photo',
      );
      await rig.feed(tester, 6000);
      expect(confirm, findsNothing);
      expect(find.text(Strings.scanNext), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('after 1.5 s of empty outline it comes back as a copy', (
      tester,
    ) async {
      // Auto add on, so the owned mug goes straight to the question.
      final alpha = matched(base.sure('alpha'));
      final rig = await openLive(tester, [always(alpha)], autoAdd: true);
      await rig.feed(tester, 1600);
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the first add',
      );
      await tester.pump();
      expect(rig.store.value.entryOf('alpha')!.duplicates, 0);
      // The mug leaves: empty frames for 2 s, then it comes back.
      await rig.feedEmpty(tester, 2000);
      expect(find.text(Strings.scanHint), findsOneWidget);
      await rig.feed(tester, 1600);
      expect(find.text(Strings.scanHaveBody), findsOneWidget);
      expect(find.text(Strings.scanHaveTitle('Alpha Mug')), findsOneWidget);
      // The stream is stopped behind the question.
      expect(rig.camera.streaming, isFalse);
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.scanHaveYes));
      await tester.pumpAndSettle();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')!.duplicates == 1,
        reason: 'the copy',
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a short empty moment does not free the mug', (tester) async {
      final rig = await openLive(tester, [
        always(matched(base.sure('alpha'))),
      ], autoAdd: true);
      await rig.feed(tester, 1600);
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      await rig.feedEmpty(tester, 800);
      await rig.feed(tester, 4000);
      expect(find.text(Strings.scanHaveBody), findsNothing);
      expect(rig.store.value.entryOf('alpha')!.duplicates, 0);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('the unsure strip', () {
    final unsure = base.unsure(['alpha', 'beta', 'gamma']);

    testWidgets('shows the top 3 after 2.5 s, and a tap adds that mug', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(unsure))]);
      await rig.feed(tester, 1600);
      expect(strip, findsNothing);
      await rig.feed(tester, 2400);
      expect(strip, findsOneWidget);
      expect(find.text(Strings.scanMaybe), findsOneWidget);
      for (final id in ['alpha', 'beta', 'gamma']) {
        expect(find.byKey(ValueKey('scan-strip-$id')), findsOneWidget);
      }
      expect(more, findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('scan-strip-beta')));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('beta')?.photo != null,
        reason: 'the add of beta',
      );
      expect(rig.store.value.isOwned('beta'), isTrue);
      expect(strip, findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('More opens the top 5 sheet and the analysis pauses', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(unsure))]);
      await rig.feed(tester, 4000);
      expect(strip, findsOneWidget);
      final callsBefore = rig.analyzer.calls;
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(base.sheet, findsOneWidget);
      expect(rig.camera.streaming, isFalse);
      // Frames that still arrive are not looked at.
      rig.camera.emit(frame(99000));
      await tester.pump();
      expect(rig.analyzer.calls, callsBefore);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(rig.camera.streaming, isTrue);
    });

    testWidgets('goes when the outline has been empty for a second', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(unsure))]);
      await rig.feed(tester, 4000);
      expect(strip, findsOneWidget);
      await rig.feedEmpty(tester, 600);
      expect(strip, findsOneWidget);
      await rig.feedEmpty(tester, 1200);
      expect(strip, findsNothing);
    });
  });

  group('the camera and the app', () {
    testWidgets('pause stops the stream, resume starts it again', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      expect(rig.camera.streaming, isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(rig.camera.streaming, isFalse);
      expect(rig.camera.isOpen, isFalse);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(rig.camera.isOpen, isTrue);
      expect(rig.camera.streaming, isTrue);
      expect(rig.camera.frameStarts, 2);
    });

    testWidgets('the manual shutter stops the stream during the shot', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      await tester.tap(base.shutter);
      await tester.pump();
      expect(rig.camera.streaming, isFalse);
      await tester.pumpAndSettle();
    });

    testWidgets('leaving the screen stops the stream and frees the analyzer', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();
      expect(rig.camera.streaming, isFalse);
      expect(rig.camera.disposes, greaterThan(0));
      expect(rig.analyzer.disposed, isTrue);
    });
  });

  group('one look at a time', () {
    testWidgets('a fast stream starts no second look while one runs', (
      tester,
    ) async {
      final gate = Completer<FrameOutcome>();
      final rig = await openLive(tester, [() => gate.future]);
      await rig.feed(tester, 6000, step: 130);
      expect(rig.analyzer.calls, 1);
      expect(rig.analyzer.peak, 1);
      gate.complete(const FrameEmpty(FrameTimings(), 'x'));
      await tester.pump();
      await rig.feed(tester, 1000, step: 130);
      expect(rig.analyzer.calls, greaterThan(1));
      expect(rig.analyzer.peak, 1);
    });

    testWidgets('looks start at least 350 ms apart', (tester) async {
      final rig = await openLive(tester, [
        always(const FrameEmpty(FrameTimings(), 'x')),
      ]);
      // Frames every 130 ms for 2.6 s: at most one look per 350 ms.
      await rig.feed(tester, 2600, step: 130);
      expect(rig.analyzer.calls, lessThanOrEqualTo(2600 ~/ 350 + 1));
      expect(rig.analyzer.calls, greaterThan(2));
    });

    testWidgets('closing during a look is clean and adds nothing', (
      tester,
    ) async {
      final gate = Completer<FrameOutcome>();
      final rig = await openLive(tester, [() => gate.future]);
      await rig.feed(tester, 800);
      expect(rig.analyzer.running, 1);
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();
      gate.complete(matched(base.sure('alpha')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(rig.store.value.entries, isEmpty);
    });

    testWidgets('a look that ends after a card opened is dropped', (
      tester,
    ) async {
      // Look 1 and 2 are quick and sure; look 3 is slow and would be sure too.
      final late = Completer<FrameOutcome>();
      final rig = await openLive(tester, [
        always(matched(base.sure('alpha'))),
        always(matched(base.sure('alpha'))),
        () => late.future,
      ]);
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      late.complete(matched(base.sure('beta')));
      await tester.pump();
      // Still the first card, for alpha.
      expect(find.text('Alpha Mug'), findsWidgets);
    });
  });

  group('the cheap gates', () {
    testWidgets('a moving picture is not looked at and says "Hold still"', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      for (var i = 1; i <= 12; i++) {
        rig.camera.emit(frame(i * 150, shift: i * 8));
        await tester.pump();
      }
      expect(rig.analyzer.calls, 0);
      expect(find.text(Strings.scanHold), findsOneWidget);
    });

    testWidgets('an empty outline is not looked at and says "Fit a mug"', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(base.sure('alpha')))]);
      await rig.feedEmpty(tester, 3000);
      expect(rig.analyzer.calls, 0);
      expect(find.text(Strings.scanHint), findsOneWidget);
    });

    testWidgets('a blurry result says "Hold still" and adds nothing', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(const FrameBlurry(FrameTimings())),
      ]);
      await rig.feed(tester, 3000);
      expect(rig.analyzer.calls, greaterThan(0));
      expect(find.text(Strings.scanHold), findsOneWidget);
      expect(confirm, findsNothing);
    });

    testWidgets('a result with no mug in it says "Fit a mug"', (tester) async {
      final rig = await openLive(tester, [
        always(const FrameEmpty(FrameTimings(), 'mask tooSmall')),
      ]);
      await rig.feed(tester, 3000);
      expect(find.text(Strings.scanHint), findsOneWidget);
    });

    testWidgets('a phone that cannot cut out stops the loop and says so', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(const FrameUnavailable(FrameTimings())),
      ]);
      await rig.feed(tester, 1000);
      expect(find.text(Strings.scanNoCutout), findsOneWidget);
      expect(rig.camera.streaming, isFalse);
    });
  });
}
