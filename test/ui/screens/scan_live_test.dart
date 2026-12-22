import 'dart:typed_data';
import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';
import 'package:mukihylly/data/frame_analyzer.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/frame_gate.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/outline_region.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';
import 'package:mukihylly/ui/screens/scan_screen.dart';

import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fake_segmenter.dart';
import '../../helpers/generated_mug.dart';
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

/// A live cut-out: transparent in one corner.
final RgbaImage cutout = (() {
  final image = RgbaImage(8, 8, Uint8List.fromList(boxCrop.pixels));
  image.pixels[3] = 0;
  return image;
})();

/// A box-crop look: an opaque square, no cut-out.
final RgbaImage boxCrop = (() {
  final image = RgbaImage.blank(8, 8);
  for (var i = 0; i < image.pixels.length; i += 4) {
    image.pixels.setRange(i, i + 4, const [200, 80, 60, 255]);
  }
  return image;
})();

/// [frame] with its top three rows inverted: a small change, like a hand
/// tremor (6 or more, as measured on the phone, but under
/// [ScanGates.maxMotion]).
CameraFrame trembled(int atMs) {
  final f = frame(atMs);
  final px = f.rgba!.pixels;
  for (var i = 0; i < 64 * 3 * 4; i += 4) {
    px[i] = px[i + 1] = px[i + 2] = 255 - px[i];
  }
  return f;
}

/// A live result over the run score but under the one-look score, that does
/// not pass the strict auto-add rule: it takes two looks in a row to ask
/// (most live tests are about the run). [strict] is one that asks on the
/// first look.
MatchResult run(String id) => MatchResult(
  top: [MatchCandidate(id, 0.76), const MatchCandidate('beta', 0.5)],
  autoAdd: false,
);

MatchResult strict(String id) => base.sure(id);

/// [r] with a match vector, as a live look has.
MatchResult withLook(MatchResult r) => MatchResult(
  top: r.top,
  autoAdd: r.autoAdd,
  why: r.why,
  vector: Float32List.fromList([0.25, 0.5, 0.75]),
);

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

  /// One look at a time, as before the pipelining: the screen's rules are
  /// tested on their own.
  @override
  bool get readyForNext => running == 0;

  /// What [cutPhoto] gives, and how often it was asked.
  RgbaImage? photo;
  int photoCuts = 0;

  /// When set, [cutPhoto] waits for it (a slow full cut).
  Completer<void>? photoGate;

  @override
  Future<RgbaImage?> cutPhoto(CameraFrame frame, FrameRegion region) async {
    photoCuts++;
    await photoGate?.future;
    return photo;
  }

  @override
  Future<void> dispose() async => disposed = true;
}

FutureOr<FrameOutcome> Function() always(FrameOutcome o) =>
    () => o;

/// A matcher that records what the screen teaches it.
class Learner extends base.ScriptedMatcher implements LearningMatcher {
  Learner() : super([base.sure('alpha')]);
  final log = <String>[];
  final vectors = <Float32List>[];

  @override
  Future<void> learn(String mugId, Float32List vector) async {
    log.add('learn $mugId');
    vectors.add(vector);
  }

  @override
  Future<void> unlearn(String mugId, Float32List vector) async =>
      log.add('unlearn $mugId');

  @override
  Future<void> forget(String mugId, Float32List look) async =>
      log.add('forget $mugId');
}

class Rig {
  Rig(
    this.camera,
    this.analyzer,
    this.pipeline,
    this.store,
    this.docs,
    this.matcher,
  );

  final FakeCameraGateway camera;
  final ScriptedAnalyzer analyzer;
  final FakePipeline pipeline;
  final dynamic store;
  final Directory docs;
  final base.ScriptedMatcher matcher;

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
  String language = 'en',
  Map<String, CollectionEntry>? entries,
  base.ScriptedMatcher? matcher,
  FakeCameraGateway? camera,
  FakeSegmenter? segmenter,
  CaptureDiagnostics? diagnostics,
  Future<File?> Function()? pickPhoto,
}) async {
  final docs = Directory.systemTemp.createTempSync('scan-live');
  addTearDown(() => docs.deleteSync(recursive: true));
  final store = fakeCollection(
    entries: entries ?? {},
    settings: AppSettings(autoAddScans: autoAdd, language: language),
  );
  camera ??= FakeCameraGateway();
  final analyzer = ScriptedAnalyzer(script);
  final pipeline = FakePipeline(
    result: PhotoReady(tinyPng(), cutout: true),
    segmenter: segmenter,
  );
  tester.view
    ..physicalSize = const Size(822, 1782)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  matcher ??= base.ScriptedMatcher([base.sure('alpha')]);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: store,
      capture: CaptureServices(
        photos: PhotoStore(docs),
        pipeline: pipeline,
        camera: () => camera!,
        diagnostics: diagnostics,
        pickPhoto: pickPhoto ?? () async => null,
        // With a segmenter given, the screen builds the real analyzer.
        frameAnalyzer: segmenter == null ? (_) => analyzer : null,
      ),
      matcher: matcher,
    ),
  );
  await tester.pumpAndSettle();
  await base.openScan(tester);
  return Rig(camera, analyzer, pipeline, store, docs, matcher);
}

/// Runs the fake clock and real time (the photo is saved to a file) until the
/// scan screen has closed.
Future<void> untilGone(WidgetTester tester) async {
  final clock = Stopwatch()..start();
  while (find.byType(ScanScreen).evaluate().isNotEmpty) {
    if (clock.elapsed > const Duration(seconds: 15)) {
      throw TestFailure('The scan screen did not close.');
    }
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  await tester.pumpAndSettle();
}

/// Lets a shutter or gallery photo go through the pipeline.
Future<void> letPhotoRun(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pumpAndSettle();
}

final Finder confirm = find.byKey(const ValueKey('scan-confirm'));
final Finder yes = find.byKey(const ValueKey('scan-confirm-yes'));
final Finder no = find.byKey(const ValueKey('scan-confirm-no'));
final Finder own = find.byKey(const ValueKey('scan-confirm-own'));
final Finder strip = find.byKey(const ValueKey('scan-strip'));
final Finder more = find.byKey(const ValueKey('scan-more'));
final Finder again = find.byKey(const ValueKey('scan-again'));
final Finder search = find.byKey(const ValueKey('scan-search'));
final Finder searchSheet = find.byKey(const ValueKey('scan-search-sheet'));
Finder stripMug(String id) => find.byKey(ValueKey('scan-strip-$id'));

void main() {
  group('the live loop', () {
    testWidgets('starts the stream when the camera is ready, with the hint', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      expect(rig.camera.streaming, isTrue);
      expect(rig.camera.frameStarts, 1);
      expect(find.text(Strings.scanHint), findsOneWidget);
    });

    testWidgets('two sure frames in a row ask "Is this the right mug?"', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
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
        always(matched(run('alpha'))),
        always(matched(base.unsure(['alpha', 'beta']))),
      ]);
      await rig.feed(tester, 2400);
      expect(confirm, findsNothing);
      expect(rig.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('Yes adds the mug with the catalog picture, no bake', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      expect(rig.store.value.entryOf('alpha')!.photo, isNull);
      expect(rig.pipeline.baked, 0);
      expect(rig.analyzer.photoCuts, 0);
      expect(base.chip, findsOneWidget);
      expect(rig.camera.streaming, isTrue);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('the card, the top 5 and the summary use the local name', (
      tester,
    ) async {
      addTearDown(() => L10n.setLanguage('en'));
      final rig = await openLive(tester, [
        always(matched(run('alpha'))),
      ], language: 'nb');
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      expect(find.text('Alfakopp'), findsWidgets);
      expect(find.textContaining('Bekk'), findsWidgets);
      expect(find.text('Alpha Mug'), findsNothing);
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(base.done);
      await tester.pumpAndSettle();
      expect(find.text('Alfakopp'), findsWidgets);
      expect(find.text('Alpha Mug'), findsNothing);
    });

    testWidgets('a strict match asks on the first look', (tester) async {
      final rig = await openLive(tester, [always(matched(strict('alpha')))]);
      // The first frame only starts the steadiness look; the next is looked
      // at, and that one look is enough.
      await rig.feed(tester, 800);
      expect(rig.analyzer.calls, 1);
      expect(confirm, findsOneWidget);
    });

    testWidgets('Add with my own photo keeps the cut-out as a baked photo', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      expect(own, findsOneWidget);
      await tester.tap(own);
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

    testWidgets('the camera is zoomed in for the scan', (tester) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      expect(rig.camera.zoom, ScanCamera.zoom);
    });

    testWidgets(
      'the same top mug on three frames asks, even when the auto-add rule '
      'says no',
      (tester) async {
        // Live phone frames scored under the auto-add rule's limits (fitted on
        // product photos), so the question never came.
        final close = MatchResult(
          top: const [
            MatchCandidate('alpha', 0.92),
            MatchCandidate('beta', 0.88),
          ],
          autoAdd: false,
          why: 'margin 0.040 < 0.050',
        );
        final rig = await openLive(tester, [always(matched(close))]);
        await rig.feed(tester, 1600);
        expect(confirm, findsOneWidget);
        expect(rig.store.value.entryOf('alpha'), isNull);
      },
    );

    testWidgets('Add with my own photo cuts the whole frame, not the live '
        'cut-out', (tester) async {
      final sharp = RgbaImage.blank(32, 32);
      final rig = await openLive(tester, [
        always(
          FrameMatched(
            const FrameTimings(),
            run('alpha'),
            cutout,
            frame: frame(0),
            region: const FrameRegion(0, 0, 1, 1),
          ),
        ),
      ]);
      rig.analyzer.photo = sharp;
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      expect(rig.analyzer.photoCuts, 0, reason: 'only when asked for');
      await tester.tap(own);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the baked photo',
      );
      expect(identical(rig.pipeline.lastBakeInput, sharp), isTrue);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a full-frame cut that fails keeps the live cut-out', (
      tester,
    ) async {
      final cut = cutout;
      final rig = await openLive(tester, [
        always(
          FrameMatched(
            const FrameTimings(),
            run('alpha'),
            cut,
            frame: frame(0),
            region: const FrameRegion(0, 0, 1, 1),
          ),
        ),
      ]);
      await rig.feed(tester, 1600);
      await tester.tap(own);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the baked photo',
      );
      expect(rig.analyzer.photoCuts, 1);
      expect(identical(rig.pipeline.lastBakeInput, cut), isTrue);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a box-crop look whose full cut fails says the own photo '
        'could not be used', (tester) async {
      // The box crop is an opaque square: no cut-out to fall back on.
      final rig = await openLive(tester, [
        always(
          FrameMatched(
            const FrameTimings(),
            run('alpha'),
            boxCrop,
            frame: frame(0),
            region: const FrameRegion(0, 0, 1, 1),
          ),
        ),
      ]);
      await rig.feed(tester, 1600);
      await tester.tap(own);
      await tester.pump();
      await pumpUntil(
        tester,
        () => find.text(Strings.scanOwnPhotoFailed).evaluate().isNotEmpty,
        reason: 'the notice',
      );
      expect(rig.store.value.entryOf('alpha'), isNotNull);
      expect(rig.store.value.entryOf('alpha')?.photo, isNull);
      expect(rig.pipeline.lastBakeInput, isNull);
      await tester.pump(const Duration(seconds: 5));
    });

    /// A clear look of alpha with gamma, beta and delta behind it.
    MatchResult clear() => MatchResult(
      top: const [
        MatchCandidate('alpha', 0.9),
        MatchCandidate('gamma', 0.7),
        MatchCandidate('beta', 0.65),
        MatchCandidate('delta', 0.6),
      ],
      autoAdd: false,
    );

    testWidgets('a clear look asks at once, before any strip', (tester) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      expect(rig.analyzer.calls, 1);
      expect(confirm, findsOneWidget);
      expect(strip, findsNothing);
    });

    testWidgets('No shows the strip of the next three, not the mug turned '
        'down; the loop waits; Scan again goes on', (tester) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing);
      expect(base.sheet, findsNothing);
      expect(strip, findsOneWidget);
      expect(find.text(Strings.scanMaybe), findsOneWidget);
      expect(stripMug('alpha'), findsNothing);
      for (final id in ['gamma', 'beta', 'delta']) {
        expect(stripMug(id), findsOneWidget);
      }
      expect(more, findsOneWidget);
      expect(search, findsOneWidget);
      // Frozen: frames that arrive are not looked at.
      final calls = rig.analyzer.calls;
      await rig.feed(tester, 1200);
      expect(rig.analyzer.calls, calls);
      expect(strip, findsOneWidget);
      await tester.tap(again);
      await tester.pumpAndSettle();
      expect(strip, findsNothing);
      expect(rig.store.value.entryOf('alpha'), isNull);
      expect(rig.camera.streaming, isTrue);
    });

    testWidgets('No, then Scan again on the same mug: the others come up '
        'again, not a dead end', (tester) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(no);
      await tester.pumpAndSettle();
      await tester.tap(again);
      await tester.pumpAndSettle();
      expect(strip, findsNothing);
      await rig.feed(tester, 2400);
      expect(confirm, findsNothing);
      expect(strip, findsOneWidget);
      expect(stripMug('alpha'), findsNothing);
      expect(stripMug('gamma'), findsOneWidget);
      // More leaves it out too.
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(base.choice('alpha'), findsNothing);
      expect(base.choice('gamma'), findsOneWidget);
    });

    testWidgets('a "No" is forgotten once the mug has been away: a later '
        'Undo lists that mug (review L2)', (tester) async {
      final rig = await openLive(
        tester,
        [always(matched(clear()))],
        matcher: base.ScriptedMatcher([
          base.unsure(['beta', 'gamma']),
        ]),
      );
      await rig.feed(tester, 800);
      await tester.tap(no);
      await tester.pumpAndSettle();
      // The shutter takes the strip away.
      await base.shoot(tester);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      await rig.feedEmpty(tester, 2400);
      await rig.feed(tester, 1200);
      expect(confirm, findsOneWidget);
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      await tester.pump();
      await tester.tap(base.undo);
      await tester.pumpAndSettle();
      expect(base.sheet, findsOneWidget);
      expect(base.choice('alpha'), findsOneWidget);
    });

    testWidgets('a mug picked in the strip after No is added', (tester) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(no);
      await tester.pumpAndSettle();
      await tester.tap(stripMug('beta'));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('beta'),
        reason: 'the add',
      );
      expect(rig.store.value.entryOf('beta')!.photo, isNull);
      expect(rig.store.value.isOwned('alpha'), isFalse);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('More after No lists the top 5 without the mug turned down', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(no);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(base.sheet, findsOneWidget);
      expect(base.choice('alpha'), findsNothing);
      expect(base.choice('gamma'), findsOneWidget);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(base.sheet, findsNothing);
      expect(rig.camera.streaming, isTrue);
    });

    testWidgets('Search after No finds any mug by name and adds it', (
      tester,
    ) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(withLook(clear()))),
      ], matcher: learner);
      await rig.feed(tester, 800);
      await tester.tap(no);
      await tester.pumpAndSettle();
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(searchSheet, findsOneWidget);
      expect(strip, findsNothing);
      expect(rig.camera.streaming, isFalse);
      await tester.enterText(
        find.byKey(const ValueKey('scan-search-field')),
        'zzz-no-such',
      );
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanSearchEmpty), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('scan-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      final hit = find.byKey(const ValueKey('scan-search-alpha'));
      expect(hit, findsOneWidget);
      expect(find.byKey(const ValueKey('scan-search-beta')), findsNothing);
      await tester.tap(hit);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      expect(searchSheet, findsNothing);
      expect(learner.log, ['learn alpha']);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('Back in the search goes back to the live loop', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(no);
      await tester.pumpAndSettle();
      await tester.tap(search);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('scan-search-back')));
      await tester.pumpAndSettle();
      expect(searchSheet, findsNothing);
      expect(rig.camera.streaming, isTrue);
      expect(rig.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('the card is read out with the mug\'s name', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      final question = tester.getSemantics(
        find.byKey(const ValueKey('scan-confirm-question')),
      );
      expect(question.label, Strings.scanConfirmSpoken('Alpha Mug'));
      expect(question.flagsCollection.isLiveRegion, isTrue);
      expect(question.flagsCollection.isHeader, isTrue);
      handle.dispose();
    });
  });

  group('the shutter and the gallery confirm too', () {
    testWidgets('a sure shot asks first; my own photo keeps the shot', (
      tester,
    ) async {
      final w = await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        autoAdd: false,
      );
      await base.shoot(tester);
      expect(confirm, findsOneWidget);
      expect(find.text(Strings.scanConfirmTitle), findsOneWidget);
      expect(w.store.value.entryOf('alpha'), isNull);
      await tester.tap(own);
      await tester.pumpAndSettle();
      await base.waitCount(tester, 1);
      expect(w.store.value.isOwned('alpha'), isTrue);
      expect(w.photoFile('alpha'), isTrue);
      expect(confirm, findsNothing);
      expect(base.chip, findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('No on a shot opens the top 5, and a pick adds it', (
      tester,
    ) async {
      final w = await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        autoAdd: false,
      );
      await base.shoot(tester);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(confirm, findsNothing);
      expect(base.sheet, findsOneWidget);
      await tester.tap(base.choice('beta'));
      await tester.pumpAndSettle();
      await base.waitCount(tester, 1);
      expect(w.store.value.isOwned('beta'), isTrue);
      expect(w.store.value.entryOf('alpha'), isNull);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a sure gallery photo asks first too', (tester) async {
      final w = await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        autoAdd: false,
      );
      w.picked = File('${w.docs.path}/g.jpg')..writeAsBytesSync(tinyPng());
      await tester.tap(base.gallery);
      await letPhotoRun(tester);
      expect(confirm, findsOneWidget);
      expect(w.store.value.entryOf('alpha'), isNull);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(base.sheet, findsOneWidget);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(w.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('with the setting on, a sure shot is added at once', (
      tester,
    ) async {
      final w = await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
      );
      await base.shoot(tester);
      await base.waitCount(tester, 1);
      expect(confirm, findsNothing);
      expect(w.store.value.isOwned('alpha'), isTrue);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('an unsure shot still goes straight to the list', (
      tester,
    ) async {
      await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([
          base.unsure(['beta', 'alpha']),
        ]),
        autoAdd: false,
      );
      await base.shoot(tester);
      expect(confirm, findsNothing);
      expect(base.sheet, findsOneWidget);
    });
  });

  group('the setting "Add sure matches automatically"', () {
    testWidgets('ON adds without the card, with Undo and the count', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(matched(strict('alpha'))),
      ], autoAdd: true);
      await rig.feed(tester, 1600);
      await base.waitCount(tester, 1);
      expect(confirm, findsNothing);
      expect(base.chip, findsOneWidget);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets(
      'ON adds a strict match with the catalog picture once the bake agrees',
      (tester) async {
        final rig = await openLive(tester, [
          always(matched(strict('alpha'))),
        ], autoAdd: true);
        await rig.feed(tester, 1600);
        await pumpUntil(
          tester,
          () => rig.store.value.isOwned('alpha'),
          reason: 'the add',
        );
        expect(rig.store.value.entryOf('alpha')!.photo, isNull);
        expect(rig.matcher.calls, 1, reason: 'the re-match on the bake');
        expect(rig.pipeline.baked, 1);
        expect(confirm, findsNothing);
        await tester.pump(const Duration(seconds: 5));
      },
    );

    testWidgets('a screen left during the full cut starts no bake (review '
        'of #157)', (tester) async {
      final rig = await openLive(tester, [
        always(
          FrameMatched(
            const FrameTimings(),
            strict('alpha'),
            boxCrop,
            frame: frame(0),
            region: const FrameRegion(0, 0, 1, 1),
          ),
        ),
      ], autoAdd: true);
      final gate = rig.analyzer.photoGate = Completer<void>();
      await rig.feed(tester, 1600);
      expect(rig.analyzer.photoCuts, 1);
      await tester.pumpWidget(const SizedBox());
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(rig.pipeline.baked, 0);
      expect(rig.matcher.calls, 0);
    });

    testWidgets('ON asks with the card when the bake says another mug', (
      tester,
    ) async {
      final rig = await openLive(
        tester,
        [always(matched(strict('alpha')))],
        autoAdd: true,
        matcher: base.ScriptedMatcher([base.sure('beta')]),
      );
      await rig.feed(tester, 1600);
      await pumpUntil(
        tester,
        () => confirm.evaluate().isNotEmpty,
        reason: 'the card',
      );
      expect(rig.store.value.entryOf('alpha'), isNull);
      expect(rig.matcher.calls, 1);
    });

    testWidgets('Undo of a live add opens the likely mugs, not a dead end '
        '(review of 0b4eb38)', (tester) async {
      final rig = await openLive(tester, [
        always(matched(strict('alpha'))),
      ], autoAdd: true);
      await rig.feed(tester, 1600);
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      await tester.pump();
      await tester.tap(base.undo);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha') == null,
        reason: 'the undo',
      );
      await tester.pumpAndSettle();
      expect(base.sheet, findsOneWidget);
      expect(rig.camera.streaming, isFalse);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(rig.camera.streaming, isTrue);
    });

    testWidgets('ON asks with the card for a mug sure only by its score', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(matched(run('alpha'))),
      ], autoAdd: true);
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      expect(rig.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('OFF does no bake and no second match before Yes', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      expect(rig.matcher.calls, 0);
      expect(rig.pipeline.baked, 0);
    });

    testWidgets('OFF never adds by itself, however long the mug stays', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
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
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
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
      final alpha = matched(strict('alpha'));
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

    testWidgets('an added mug does not keep its camera frame (review M4)', (
      tester,
    ) async {
      final frames = <WeakReference<CameraFrame>>[];
      FutureOr<FrameOutcome> look() {
        final f = frame(0);
        frames.add(WeakReference(f));
        return FrameMatched(
          const FrameTimings(),
          strict('alpha'),
          cutout,
          frame: f,
          region: const FrameRegion(0, 0, 1, 1),
        );
      }

      final rig = await openLive(tester, [look]);
      await rig.feed(tester, 1200);
      expect(confirm, findsOneWidget);
      final asked = frames.last;
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      await tester.pumpAndSettle();
      // Newer looks, and the Undo chip goes.
      await rig.feed(tester, 8000);
      expect(frames.last, isNot(same(asked)));
      await tester.pump(MotionSpecs.noteHoldUndo);
      await tester.pumpAndSettle();
      expect(base.chip, findsNothing);
      await tester.runAsync(() async {
        for (var i = 0; i < 60 && asked.target != null; i++) {
          // Enough garbage to make the collector run.
          final waste = [for (var n = 0; n < 8; n++) Uint8List(4 << 20)];
          expect(waste, hasLength(8));
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      expect(asked.target, isNull);
    });

    testWidgets('the time to the first card starts with the new mug, not with '
        'the one just added', (tester) async {
      final d = CaptureDiagnostics();
      var next = false;
      final rig = await openLive(tester, [
        () => matched(strict(next ? 'gamma' : 'alpha')),
      ], diagnostics: d);
      Future<void> realTime(int ms) => tester.runAsync(
        () => Future<void>.delayed(Duration(milliseconds: ms)),
      );
      int firstCard() => int.parse(
        RegExp(r'first card at (\d+) ms')
            .allMatches(d.events.join('\n'))
            .last
            .group(1)!,
      );
      await rig.feed(tester, 1200);
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      await tester.pumpAndSettle();
      // Alpha still stands there and is looked at for a while.
      await rig.feed(tester, 4000);
      await realTime(3000);
      next = true;
      await rig.feed(tester, 8000);
      expect(confirm, findsOneWidget);
      expect(firstCard(), lessThan(3000));
      await tester.pump(const Duration(seconds: 5));
    });

    for (final answer in ['yes', 'no', 'list']) {
      testWidgets('a gallery photo of another mug ($answer) does not bring a '
          'question about the mug that still stands there', (tester) async {
        final docs = Directory.systemTemp.createTempSync('scan-gallery');
        addTearDown(() => docs.deleteSync(recursive: true));
        final photo = File('${docs.path}/g.jpg')..writeAsBytesSync(tinyPng());
        final rig = await openLive(
          tester,
          [always(matched(strict('alpha')))],
          matcher: base.ScriptedMatcher([
            if (answer == 'list')
              base.unsure(['gamma', 'beta'])
            else
              base.sure('gamma'),
          ]),
          pickPhoto: () async => photo,
        );
        await rig.feed(tester, 1200);
        await tester.tap(yes);
        await tester.pump();
        await pumpUntil(
          tester,
          () => rig.store.value.isOwned('alpha'),
          reason: 'the live add',
        );
        await tester.pumpAndSettle();
        await rig.feed(tester, 1600);
        expect(confirm, findsNothing);

        await tester.tap(base.gallery);
        await letPhotoRun(tester);
        if (answer == 'list') {
          await tester.tap(base.choice('gamma'));
        } else {
          expect(confirm, findsOneWidget);
          await tester.tap(answer == 'yes' ? yes : no);
        }
        await tester.pump();
        if (answer == 'no') {
          await tester.pumpAndSettle();
          await tester.tap(base.none);
        } else {
          await pumpUntil(
            tester,
            () => rig.store.value.isOwned('gamma'),
            reason: 'the gallery add',
          );
        }
        await tester.pumpAndSettle();
        await rig.feed(tester, 3600);
        expect(confirm, findsNothing);
        await tester.pump(const Duration(seconds: 5));
      });
    }

    testWidgets('a short empty moment does not free the mug', (tester) async {
      final rig = await openLive(tester, [
        always(matched(strict('alpha'))),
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

  group('a mug the user picked is dealt with', () {
    /// The look of the mug that was just taught to the phone.
    MatchResult lifted(String id) => MatchResult(
      top: [
        MatchCandidate(id, 0.96, personal: true),
        const MatchCandidate('delta', 0.7),
      ],
      autoAdd: false,
    );

    /// Looks that are unsure until [picked] is set, then clearly that mug.
    late String? picked;
    setUp(() => picked = null);
    FutureOr<FrameOutcome> look() => matched(
      withLook(
        picked == null
            ? base.unsure(['alpha', 'beta', 'gamma'])
            : lifted(picked!),
      ),
    );

    Future<void> noSecondQuestion(WidgetTester tester, Rig rig) async {
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned(picked!),
        reason: 'the add',
      );
      await tester.pumpAndSettle();
      final calls = rig.analyzer.calls;
      await rig.feed(tester, 8000);
      expect(rig.analyzer.calls, greaterThan(calls), reason: 'it looks on');
      expect(confirm, findsNothing);
      expect(find.text(Strings.scanHaveBody), findsNothing);
      expect(find.text(Strings.scanNext), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    }

    testWidgets('from the strip', (tester) async {
      final rig = await openLive(tester, [look]);
      await rig.feed(tester, 2000);
      picked = 'beta';
      await tester.tap(stripMug('beta'));
      await noSecondQuestion(tester, rig);
    });

    testWidgets('from More', (tester) async {
      final rig = await openLive(tester, [look]);
      await rig.feed(tester, 2000);
      await tester.tap(more);
      await tester.pumpAndSettle();
      picked = 'gamma';
      await tester.tap(base.choice('gamma'));
      await noSecondQuestion(tester, rig);
    });

    testWidgets('from the search', (tester) async {
      final rig = await openLive(tester, [look]);
      await rig.feed(tester, 2000);
      await tester.tap(search);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('scan-search-field')),
        'delta',
      );
      await tester.pumpAndSettle();
      picked = 'delta';
      await tester.tap(find.byKey(const ValueKey('scan-search-delta')));
      await noSecondQuestion(tester, rig);
    });

    testWidgets('an owned mug whose copy was turned down is not asked about '
        'again', (tester) async {
      final rig = await openLive(
        tester,
        [look],
        entries: {'beta': base.owned()},
      );
      await rig.feed(tester, 2000);
      picked = 'beta';
      await tester.tap(stripMug('beta'));
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanHaveBody), findsOneWidget);
      await tester.tap(find.text(Strings.scanHaveNo));
      await noSecondQuestion(tester, rig);
      expect(rig.store.value.entryOf('beta')!.duplicates, 0);
    });
  });

  group('the phone learns the user\'s mugs', () {
    testWidgets('a strip tap keeps the look for that mug; Undo drops it', (
      tester,
    ) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(withLook(base.unsure(['alpha', 'beta', 'gamma'])))),
      ], matcher: learner);
      await rig.feed(tester, 2000);
      await tester.tap(find.byKey(const ValueKey('scan-strip-beta')));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('beta'),
        reason: 'the add of beta',
      );
      expect(learner.log, ['learn beta']);
      expect(learner.vectors.single, [0.25, 0.5, 0.75]);
      await tester.tap(base.undo);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('beta') == null,
        reason: 'the undo',
      );
      expect(learner.log, ['learn beta', 'unlearn beta']);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('Yes on a live card keeps the look', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(withLook(run('alpha')))),
      ], matcher: learner);
      await rig.feed(tester, 1600);
      await tester.tap(yes);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      expect(learner.log, ['learn alpha']);
      await tester.pump(const Duration(seconds: 5));
    });

    MatchResult own(double score) => withLook(
      MatchResult(
        top: [
          MatchCandidate('alpha', score, personal: true),
          const MatchCandidate('beta', 0.6),
        ],
        autoAdd: false,
      ),
    );

    testWidgets('No on a question that came from an own reference drops that '
        'reference (review M2)', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(own(0.97))),
      ], matcher: learner);
      await rig.feed(tester, 1200);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(learner.log, ['forget alpha']);
    });

    testWidgets('No on a catalog question about the second mug keeps its '
        'reference, when the refused mug still leads by its own', (
      tester,
    ) async {
      final learner = Learner();
      var second = false;
      final rig = await openLive(tester, [
        () => matched(
          withLook(
            MatchResult(
              top: [
                MatchCandidate('alpha', second ? 0.93 : 0.97, personal: true),
                MatchCandidate('beta', second ? 0.85 : 0.6),
                const MatchCandidate('gamma', 0.5),
              ],
              autoAdd: false,
            ),
          ),
        ),
      ], matcher: learner);
      await rig.feed(tester, 1200);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(learner.log, ['forget alpha']);
      second = true;
      await tester.tap(again);
      await tester.pumpAndSettle();
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(learner.log, ['forget alpha']);
    });

    testWidgets('No on a catalog question forgets nothing', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(withLook(run('alpha')))),
      ], matcher: learner);
      await rig.feed(tester, 1600);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(learner.log, isEmpty);
    });

    for (final (score, log) in [
      (0.96, <String>[]),
      (0.93, ['learn alpha']),
    ]) {
      testWidgets('Yes on a look at $score of an own reference keeps '
          '${log.isEmpty ? 'no near-copy' : 'the new angle'} (review M3)', (
        tester,
      ) async {
        final learner = Learner();
        final rig = await openLive(tester, [
          always(matched(own(score))),
        ], matcher: learner);
        await rig.feed(tester, 1200);
        await tester.tap(yes);
        await tester.pump();
        await pumpUntil(
          tester,
          () => rig.store.value.isOwned('alpha'),
          reason: 'the add',
        );
        expect(learner.log, log);
        await tester.pump(const Duration(seconds: 5));
      });
    }

    testWidgets('a photo of a mug the phone knows gets the question, not the '
        'list (review M8)', (tester) async {
      await openLive(tester, [
        always(const FrameEmpty(FrameTimings(), 'x')),
      ], matcher: base.ScriptedMatcher([own(0.9)]));
      await base.shoot(tester);
      expect(confirm, findsOneWidget);
      expect(base.sheet, findsNothing);
    });

    testWidgets('a pick in the strip after No keeps the look for the pick', (
      tester,
    ) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(withLook(run('alpha')))),
      ], matcher: learner);
      await rig.feed(tester, 1600);
      await tester.tap(no);
      await tester.pumpAndSettle();
      await tester.tap(stripMug('beta'));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('beta'),
        reason: 'the add of beta',
      );
      expect(learner.log, ['learn beta']);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('an automatic add keeps nothing: the user did not say', (
      tester,
    ) async {
      final learner = Learner();
      final rig = await openLive(
        tester,
        [always(matched(withLook(strict('alpha'))))],
        autoAdd: true,
        matcher: learner,
      );
      await rig.feed(tester, 1600);
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('alpha'),
        reason: 'the add',
      );
      expect(learner.log, isEmpty);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('the unsure strip', () {
    final unsure = base.unsure(['alpha', 'beta', 'gamma']);

    testWidgets('shows the top 3 after 2 looks 1 s apart, and a tap adds', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(unsure))]);
      await rig.feed(tester, 500);
      expect(strip, findsNothing);
      await rig.feed(tester, 1500);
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
        () => rig.store.value.isOwned('beta'),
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

    testWidgets(
      'is frozen: changing and empty frames neither change nor hide it, '
      'and nothing is looked at until Scan again',
      (tester) async {
        final other = base.unsure(['gamma', 'beta', 'alpha']);
        final rig = await openLive(tester, [
          for (var i = 0; i < 60; i++)
            always(matched(i < 8 || i.isOdd ? unsure : other)),
        ]);
        await rig.feed(tester, 2000);
        expect(strip, findsOneWidget);
        List<String> shown() => [
          for (final e in tester.widgetList<Widget>(
            find.byWidgetPredicate(
              (w) =>
                  w.key != null &&
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith('scan-strip-'),
            ),
          ))
            (e.key! as ValueKey<String>).value,
        ];
        final before = shown();
        expect(before, [
          'scan-strip-alpha',
          'scan-strip-beta',
          'scan-strip-gamma',
        ]);
        final calls = rig.analyzer.calls;
        await rig.feed(tester, 3000);
        await rig.feedEmpty(tester, 2000);
        expect(strip, findsOneWidget);
        expect(shown(), before);
        expect(rig.analyzer.calls, calls, reason: 'no look while frozen');
        await tester.tap(find.byKey(const ValueKey('scan-again')));
        await tester.pump();
        expect(strip, findsNothing);
        await rig.feed(tester, 600);
        expect(rig.analyzer.calls, greaterThan(calls));
      },
    );

    testWidgets('More shows the top 5 of the look the strip came from', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(unsure))]);
      await rig.feed(tester, 2000);
      expect(strip, findsOneWidget);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(base.sheet, findsOneWidget);
      expect(strip, findsNothing);
    });
  });

  group('the camera and the app', () {
    testWidgets('pause stops the stream, resume starts it again', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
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
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await tester.tap(base.shutter);
      await tester.pump();
      expect(rig.camera.streaming, isFalse);
      await tester.pumpAndSettle();
    });

    testWidgets('leaving the screen stops the stream and frees the analyzer', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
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

    testWidgets('looks start at least 200 ms apart', (tester) async {
      final rig = await openLive(tester, [
        always(matched(base.unsure(['alpha', 'beta']))),
      ]);
      // Frames every 130 ms for 2.6 s: at most one look per 200 ms.
      await rig.feed(tester, 2600, step: 130);
      expect(
        rig.analyzer.calls,
        lessThanOrEqualTo(2600 ~/ ScanScreen.minGapMs + 1),
      );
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
      gate.complete(matched(run('alpha')));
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
      // Looks 1 to 3 are quick and sure; look 4 is slow and would be sure too.
      final late = Completer<FrameOutcome>();
      final rig = await openLive(tester, [
        always(matched(run('alpha'))),
        always(matched(run('alpha'))),
        always(matched(run('alpha'))),
        () => late.future,
      ]);
      await rig.feed(tester, 1600);
      expect(confirm, findsOneWidget);
      late.complete(matched(run('beta')));
      await tester.pump();
      // Still the first card, for alpha.
      expect(find.text('Alpha Mug'), findsWidgets);
    });
  });

  group('the cheap gates', () {
    testWidgets('a moving picture is not looked at and says "Hold still"', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      for (var i = 1; i <= 12; i++) {
        rig.camera.emit(frame(i * 150, shift: i * 8));
        await tester.pump();
      }
      expect(rig.analyzer.calls, 0);
      expect(find.text(Strings.scanHold), findsOneWidget);
    });

    testWidgets('a hand tremor during a look does not drop it or the run', (
      tester,
    ) async {
      // On the phone a look takes about 700 ms and the steadiness check runs
      // every 120 ms; one shaky check used to drop the look and the run.
      final done = <Completer<FrameOutcome>>[];
      final rig = await openLive(tester, [
        () {
          final c = Completer<FrameOutcome>();
          done.add(c);
          return c.future;
        },
      ]);
      final still = frame(0);
      final shaky = trembled(0);
      expect(
        FrameGate.motionBetween(
          still.signature(const FrameRegion(0, 0, 1, 1)),
          shaky.signature(const FrameRegion(0, 0, 1, 1)),
        ),
        allOf(greaterThanOrEqualTo(6), lessThan(ScanGates.maxMotion)),
      );
      var at = 0;
      Future<void> send(CameraFrame Function(int) make) async {
        at += 150;
        rig.camera.emit(make(at));
        await tester.pump();
      }

      await send(frame);
      await send(frame); // steady: the first look starts
      expect(done, hasLength(1));
      await send(trembled);
      await send(frame);
      done[0].complete(matched(run('alpha')));
      await tester.pump();
      await send(frame);
      await send(frame);
      expect(done, hasLength(2));
      await send(trembled);
      done[1].complete(matched(run('alpha')));
      await tester.pump();
      await tester.pump();
      expect(confirm, findsOneWidget);
    });

    testWidgets('an empty outline is not looked at and says "Fit a mug"', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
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

    testWidgets('a message stays long enough to read while the camera goes '
        'on (review M1)', (tester) async {
      final rig = await openLive(tester, [
        always(const FrameEmpty(FrameTimings(), 'x')),
      ]);
      rig.pipeline.result = const PhotoRefused(MaskVerdict.scattered);
      await base.shoot(tester);
      expect(find.text(Strings.scanRefused), findsOneWidget);
      expect(rig.camera.streaming, isTrue);
      await rig.feed(tester, 2000);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text(Strings.scanRefused), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text(Strings.scanRefused), findsNothing);
      expect(find.text(Strings.scanHint), findsOneWidget);
    });

    testWidgets('a message gives way to the card', (tester) async {
      var seen = false;
      final rig = await openLive(tester, [
        () => seen
            ? matched(strict('alpha'))
            : const FrameEmpty(FrameTimings(), 'x'),
      ]);
      rig.pipeline.result = const PhotoRefused(MaskVerdict.scattered);
      await base.shoot(tester);
      seen = true;
      await rig.feed(tester, 1200);
      expect(confirm, findsOneWidget);
      expect(find.text(Strings.scanRefused), findsNothing);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanRefused), findsNothing);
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

  group('a live view that does not work', () {
    testWidgets('three failed looks in a row stop it and say so; it is tried '
        'again a few times, not for ever (review M5)', (tester) async {
      final rig = await openLive(tester, [
        always(const FrameFailed(FrameTimings(), 'The model cannot be loaded')),
      ]);
      await rig.feed(tester, 4000);
      expect(rig.analyzer.calls, 3);
      expect(find.text(Strings.scanLiveBroken), findsOneWidget);
      expect(find.byKey(const ValueKey('shutter')), findsOneWidget);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(seconds: 6));
        await rig.feed(tester, 4000);
        expect(find.text(Strings.scanLiveBroken), findsOneWidget);
      }
      expect(rig.analyzer.calls, 3 * 7);
    });

    testWidgets('the message comes back after the message of a failed photo', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(const FrameFailed(FrameTimings(), 'The model cannot be loaded')),
      ]);
      for (var i = 0; i < 9; i++) {
        await rig.feed(tester, 4000);
        await tester.pump(const Duration(seconds: 6));
      }
      expect(find.text(Strings.scanLiveBroken), findsOneWidget);
      rig.pipeline.result = const PhotoRefused(MaskVerdict.scattered);
      await base.shoot(tester);
      expect(find.text(Strings.scanRefused), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanLiveBroken), findsOneWidget);
      expect(find.text(Strings.scanHint), findsNothing);
    });

    testWidgets('blurry frames between the failed looks do not hide them', (
      tester,
    ) async {
      var n = 0;
      final rig = await openLive(tester, [
        () {
          n++;
          return n.isOdd
              ? const FrameFailed(FrameTimings(), 'The model cannot be loaded')
              : const FrameBlurry(FrameTimings());
        },
      ]);
      await rig.feed(tester, 8000);
      expect(find.text(Strings.scanLiveBroken), findsOneWidget);
    });

    testWidgets('it works again once the cut-out model is there (review L1)', (
      tester,
    ) async {
      var there = false;
      final rig = await openLive(tester, [
        () => there
            ? matched(strict('alpha'))
            : const FrameUnavailable(FrameTimings()),
      ]);
      await rig.feed(tester, 1200);
      expect(find.text(Strings.scanNoCutout), findsOneWidget);
      there = true;
      await tester.pump(const Duration(seconds: 6));
      await rig.feed(tester, 1200);
      expect(confirm, findsOneWidget);
    });

    testWidgets('the app coming back tries it again', (tester) async {
      var there = false;
      final rig = await openLive(tester, [
        () => there
            ? matched(strict('alpha'))
            : const FrameUnavailable(FrameTimings()),
      ]);
      await rig.feed(tester, 1200);
      there = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await rig.feed(tester, 1200);
      expect(confirm, findsOneWidget);
    });
  });

  group('less work on a quiet scene', () {
    final empty = FrameEmpty(const FrameTimings(), 'mask tooSmall');

    testWidgets('an unchanged textured scene with no mug is looked at rarely', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(empty)]);
      await rig.feed(tester, 30000);
      // Without the back-off this is about 30000 / 400 = 75 looks.
      expect(rig.analyzer.calls, lessThanOrEqualTo(14));
      expect(rig.analyzer.calls, greaterThanOrEqualTo(5));
    });

    testWidgets('a change in the outline starts looking at once again', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(empty)]);
      await rig.feed(tester, 6000);
      final before = rig.analyzer.calls;
      // A different, steady picture in the outline.
      var at = 6000 + 400;
      for (var i = 0; i < 3; i++) {
        rig.camera.emit(frame(at, shift: 24));
        at += 150;
        await tester.pump();
        await tester.pump();
      }
      expect(rig.analyzer.calls, greaterThan(before));
    });

    testWidgets(
      'the mug that was just dealt with is not looked at over and over',
      (tester) async {
        final rig = await openLive(tester, [always(matched(run('alpha')))]);
        await rig.feed(tester, 1600);
        await tester.tap(yes);
        await tester.pump();
        await pumpUntil(
          tester,
          () => rig.store.value.isOwned('alpha'),
          reason: 'the add',
        );
        await tester.pump(const Duration(seconds: 5));
        await rig.feed(tester, 1000);
        final before = rig.analyzer.calls;
        // 30 s of the same mug in the outline.
        await rig.feed(tester, 30000);
        expect(rig.analyzer.calls - before, lessThanOrEqualTo(12));
      },
    );

    testWidgets('a mug that is looked at is looked at at full speed', (
      tester,
    ) async {
      // Under the strip score: no strip freezes the loop.
      final rig = await openLive(tester, [
        always(
          matched(
            const MatchResult(
              top: [MatchCandidate('alpha', 0.45), MatchCandidate('beta', 0.4)],
              autoAdd: false,
            ),
          ),
        ),
      ]);
      await rig.feed(tester, 6000);
      expect(rig.analyzer.calls, greaterThanOrEqualTo(12));
    });
  });

  group('closing', () {
    testWidgets('two taps on close while a bake runs pop only once', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      rig.pipeline.bakeDelay = const Duration(milliseconds: 300);
      await rig.feed(tester, 1600);
      await tester.tap(own);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final close = find.byTooltip(Strings.captureClose);
      await tester.tap(close);
      await tester.pump();
      await tester.tap(close, warnIfMissed: false);
      await tester.pump();
      await untilGone(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(ScanScreen), findsNothing);
      // Home is still there: only one route went.
      expect(base.ghost, findsOneWidget);
    });

    testWidgets('Done waits for a slow own-photo bake (up to 20 s)', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      rig.pipeline.bakeDelay = const Duration(seconds: 8);
      await rig.feed(tester, 1600);
      await tester.tap(own);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(base.done);
      await tester.pump(const Duration(seconds: 5));
      // Past the old 4 s cap: still waiting, the photo not lost.
      expect(find.byType(ScanScreen), findsOneWidget);
      await untilGone(tester);
      expect(rig.store.value.entryOf('alpha')!.photo, isNotNull);
    });

    testWidgets('the back gesture waits for the bake of the last add', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      rig.pipeline.bakeDelay = const Duration(milliseconds: 300);
      await rig.feed(tester, 1600);
      await tester.tap(own);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.binding.handlePopRoute();
      await tester.pump();
      // Still here while the bake runs.
      expect(find.byType(ScanScreen), findsOneWidget);
      await untilGone(tester);
      expect(find.byType(ScanScreen), findsNothing);
      expect(rig.store.value.entryOf('alpha')!.photo, isNotNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('the stream and the busy screen', () {
    testWidgets(
      'Yes on an owned mug does not restart the stream behind the question',
      (tester) async {
        final rig = await openLive(
          tester,
          [always(matched(run('alpha')))],
          entries: {'alpha': base.owned()},
        );
        await rig.feed(tester, 1600);
        expect(confirm, findsOneWidget);
        expect(rig.camera.frameStarts, 1);
        await tester.tap(yes);
        await tester.pumpAndSettle();
        expect(find.text(Strings.scanHaveBody), findsOneWidget);
        expect(rig.camera.frameStarts, 1);
        expect(rig.camera.streaming, isFalse);
        await tester.tap(find.text(Strings.scanHaveNo));
        await tester.pumpAndSettle();
        expect(rig.camera.streaming, isTrue);
      },
    );

    testWidgets(
      'a tap in the strip holds the screen busy until the add is done',
      (tester) async {
        final rig = await openLive(
          tester,
          [
            always(matched(base.unsure(['alpha', 'beta', 'gamma']))),
          ],
          entries: {'beta': base.owned()},
        );
        await rig.feed(tester, 4000);
        await tester.tap(find.byKey(const ValueKey('scan-strip-beta')));
        await tester.pumpAndSettle();
        // The mug is owned: the question is up and the stream stays off.
        expect(find.text(Strings.scanHaveBody), findsOneWidget);
        expect(rig.camera.streaming, isFalse);
        final starts = rig.camera.frameStarts;
        await tester.tap(find.text(Strings.scanHaveNo));
        await tester.pumpAndSettle();
        expect(rig.camera.frameStarts, starts + 1);
      },
    );

    testWidgets('one failed stream start is tried again', (tester) async {
      final cam = FakeCameraGateway()..failStarts = 1;
      final rig = await openLive(tester, [
        always(matched(run('alpha'))),
      ], camera: cam);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(rig.camera.frameStarts, 2);
      expect(rig.camera.streaming, isTrue);
      expect(find.text(Strings.scanLiveFailed), findsNothing);
    });

    testWidgets(
      'three failed starts in a row end the live view, with a message',
      (tester) async {
        final cam = FakeCameraGateway()..failStarts = 5;
        final rig = await openLive(tester, [
          always(matched(run('alpha'))),
        ], camera: cam);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 400));
        }
        expect(rig.camera.frameStarts, 3);
        expect(rig.camera.streaming, isFalse);
        expect(find.text(Strings.scanLiveFailed), findsOneWidget);
        // The shutter still works.
        expect(base.shutter, findsOneWidget);
      },
    );

    testWidgets(
      'a start that fails because the app went away is not a failure',
      (tester) async {
        final cam = FakeCameraGateway();
        final rig = await openLive(tester, [
          always(matched(run('alpha'))),
        ], camera: cam);
        cam.failStarts = 1;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pumpAndSettle();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(Strings.scanLiveFailed), findsNothing);
        expect(rig.camera.streaming, isTrue);
      },
    );
  });

  group('odd answers', () {
    testWidgets('a mug that is not in the catalog is skipped with no card', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(matched(run('not-in-the-catalog'))),
      ]);
      await rig.feed(tester, 2400);
      expect(confirm, findsNothing);
      expect(tester.takeException(), isNull);
      expect(find.text(Strings.scanNext), findsNothing);
    });

    testWidgets(
      'a failed look between two sure ones neither counts nor breaks the run',
      (tester) async {
        final rig = await openLive(tester, [
          always(matched(run('alpha'))),
          always(const FrameFailed(FrameTimings(), 'x')),
          always(matched(run('alpha'))),
        ]);
        await rig.feed(tester, 2000);
        expect(confirm, findsOneWidget);
      },
    );

    testWidgets('after No the pill does not say a mug was added', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      await tester.tap(no);
      await tester.pumpAndSettle();
      await tester.tap(again);
      await tester.pumpAndSettle();
      await rig.feed(tester, 2400);
      expect(find.text(Strings.scanNext), findsNothing);
      // Not a dead end either: the other candidate comes up.
      expect(strip, findsOneWidget);
    });
  });

  group('with the real analyzer', () {
    /// A 480 x 640 camera frame, white, with a drawn mug under the outline.
    CameraFrame mugOnWhite(int atMs) {
      final mug = GeneratedMug(
        canvasWidth: 480,
        canvasHeight: 640,
        left: 150,
        top: 200,
        bodyWidth: 170,
        bodyHeight: 150,
        color: const [0.8, 0.3, 0.2],
      ).build();
      final out = RgbaImage.blank(480, 640);
      for (var i = 0; i < 480 * 640; i++) {
        final a = mug.pixels[i * 4 + 3];
        for (var c = 0; c < 3; c++) {
          out.pixels[i * 4 + c] =
              (mug.pixels[i * 4 + c] * a + 255 * (255 - a)) ~/ 255;
        }
        out.pixels[i * 4 + 3] = 255;
      }
      return CameraFrame.rgba(out, atMs: atMs);
    }

    testWidgets(
      'frames go through the worker, the cut and the match to the card',
      (tester) async {
        final rig = await openLive(
          tester,
          const [],
          segmenter: FakeSegmenter(
            cutout: GeneratedMug(
              canvasWidth: 400,
              canvasHeight: 400,
              left: 60,
              top: 50,
              bodyWidth: 200,
              bodyHeight: 260,
            ).build(),
          ),
        );
        final clock = Stopwatch()..start();
        var at = 0;
        while (confirm.evaluate().isEmpty) {
          if (clock.elapsed > const Duration(seconds: 40)) {
            throw TestFailure('No card after the real analysis.');
          }
          at += 400;
          rig.camera.emit(mugOnWhite(at));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();
        }
        // The scripted matcher passes the strict rule: one look asks.
        expect(rig.matcher.calls, greaterThanOrEqualTo(1));
        expect(find.text('Alpha Mug'), findsWidgets);
        // Leaving while a look may be running ends cleanly.
        await tester.tap(no);
        await tester.pumpAndSettle();
        await tester.tap(again);
        await tester.pumpAndSettle();
        rig.camera.emit(mugOnWhite(at + 400));
        await tester.pump();
        await tester.tap(find.byTooltip(Strings.captureClose));
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
