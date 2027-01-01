import 'dart:typed_data';
import 'dart:async';
import 'dart:io';
import 'dart:ui' show Tristate;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/catalog_images.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';
import 'package:mukihylly/data/frame_analyzer.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/frame_gate.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/rgba_image.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/catalog.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/motion/motion_specs.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/scan_screen.dart';
import 'package:mukihylly/ui/widgets/whole_name.dart';

import '../../helpers/one_picture.dart';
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
/// not pass the strict auto-add rule: it takes two looks in a row to be sure
/// (most live tests are about the run). [strict] is one that is sure on the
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

  @override
  bool withoutCutout = false;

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

  /// The reference [forget] drops and gives back.
  final dropped = Float32List.fromList([9, 9, 9]);

  /// When set, [learn] waits for it (a slow save).
  Completer<void>? saving;

  @override
  Future<void> learn(String mugId, Float32List vector) async {
    log.add('learn $mugId');
    vectors.add(vector);
    await saving?.future;
  }

  @override
  Future<void> unlearn(String mugId, Float32List vector) async =>
      log.add('unlearn $mugId');

  @override
  Future<Float32List?> forget(String mugId, Float32List look) async {
    log.add('forget $mugId');
    return dropped;
  }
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
  String language = 'en',
  Map<String, CollectionEntry>? entries,
  base.ScriptedMatcher? matcher,
  FakeCameraGateway? camera,
  FakeSegmenter? segmenter,
  CaptureDiagnostics? diagnostics,
  Future<File?> Function()? pickPhoto,
  bool scripted = false,
  Catalog? catalog,
  CatalogImages? images,
}) async {
  final docs = Directory.systemTemp.createTempSync('scan-live');
  addTearDown(() => docs.deleteSync(recursive: true));
  final store = fakeCollection(
    entries: entries ?? {},
    settings: AppSettings(language: language),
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
      repository: fakeRepository(catalog: catalog ?? fixtureCatalog()),
      collection: store,
      capture: CaptureServices(
        photos: PhotoStore(docs),
        pipeline: pipeline,
        camera: () => camera!,
        diagnostics: diagnostics,
        pickPhoto: pickPhoto ?? () async => null,
        // With a segmenter given, the screen builds the real analyzer, unless
        // the test wants the [scripted] one.
        frameAnalyzer: segmenter == null || scripted ? (_) => analyzer : null,
      ),
      matcher: matcher,
      images: images,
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

final Finder strip = find.byKey(const ValueKey('scan-strip'));
final Finder more = find.byKey(const ValueKey('scan-more'));
final Finder again = find.byKey(const ValueKey('scan-again'));
final Finder search = find.byKey(const ValueKey('scan-search'));
final Finder searchSheet = find.byKey(const ValueKey('scan-search-sheet'));
Finder stripMug(String id) => find.byKey(ValueKey('scan-strip-$id'));

final Finder ownToggle = find.byKey(const ValueKey('scan-own'));

/// Taps [id] in the strip and waits for the add.
Future<void> pick(WidgetTester tester, Rig rig, String id) async {
  await tester.tap(stripMug(id));
  await tester.pump();
  await pumpUntil(tester, () => rig.store.value.isOwned(id), reason: 'the add');
}

/// Adds [id] with the user's own picture: More, the tick, the mug.
Future<void> addOwn(WidgetTester tester, String id) async {
  await tester.tap(more);
  await tester.pumpAndSettle();
  await tester.tap(ownToggle);
  await tester.pump();
  await tester.tap(base.choice(id));
  await tester.pump();
}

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

    testWidgets('two sure frames in a row show the likely mugs, no card', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      // The first frame only starts the steadiness look.
      await rig.feed(tester, 800);
      expect(rig.analyzer.calls, 1);
      expect(strip, findsNothing);
      // The second look, sooner than the unsure strip would come.
      await rig.feed(tester, 400);
      expect(rig.analyzer.calls, 2);
      expect(strip, findsOneWidget);
      expect(find.text(Strings.scanMaybe), findsOneWidget);
      expect(stripMug('alpha'), findsOneWidget);
      // The stream goes on, but nothing is looked at while the strip shows.
      await rig.feed(tester, 1200);
      expect(rig.analyzer.calls, 2);
    });

    testWidgets('one look under the one-look rule is not sure yet', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(matched(run('alpha'))),
        always(matched(base.unsure(['alpha', 'beta']))),
      ]);
      await rig.feed(tester, 800);
      expect(strip, findsNothing);
      expect(rig.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('one tap adds with the catalog picture, and the loop goes on '
        'to the next mug', (tester) async {
      var next = false;
      final rig = await openLive(tester, [
        () => matched(strict(next ? 'gamma' : 'alpha')),
      ]);
      await rig.feed(tester, 800);
      await pick(tester, rig, 'alpha');
      expect(rig.store.value.entryOf('alpha')!.photo, isNull);
      expect(rig.pipeline.baked, 0);
      expect(rig.analyzer.photoCuts, 0);
      expect(strip, findsNothing);
      expect(base.chip, findsOneWidget);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
      expect(rig.camera.streaming, isTrue);
      // The next mug, with no other tap in between.
      next = true;
      await rig.feed(tester, 1200);
      await pick(tester, rig, 'gamma');
      expect(find.text(Strings.scanCount(2)), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('the strip, the top 5 and the summary use the local name', (
      tester,
    ) async {
      addTearDown(() => L10n.setLanguage('en'));
      final rig = await openLive(tester, [
        always(matched(run('alpha'))),
      ], language: 'nb');
      await rig.feed(tester, 1600);
      // A narrow tile may break the name between syllables.
      expect(
        tester
            .widget<WholeName>(
              find.descendant(
                of: stripMug('alpha'),
                matching: find.byType(WholeName),
              ),
            )
            .name,
        'Alfakopp',
      );
      expect(find.text('Alpha Mug'), findsNothing);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.textContaining('Bekk'), findsWidgets);
      expect(find.text('Alpha Mug'), findsNothing);
      await tester.tap(base.choice('alpha'));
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

    testWidgets('a strict match is sure on the first look', (tester) async {
      final rig = await openLive(tester, [always(matched(strict('alpha')))]);
      // The first frame only starts the steadiness look; the next is looked
      // at, and that one look is enough.
      await rig.feed(tester, 800);
      expect(rig.analyzer.calls, 1);
      expect(strip, findsOneWidget);
    });

    testWidgets('Add with my own photo keeps the cut-out as a baked photo', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      await addOwn(tester, 'alpha');
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the baked photo',
      );
      final entry = rig.store.value.entryOf('alpha')!;
      expect(entry.mark, Mark.owned);
      expect(entry.photoCutout, isTrue);
      expect(rig.pipeline.baked, 1);
      expect(base.sheet, findsNothing);
      expect(base.chip, findsOneWidget);
      expect(find.text(Strings.scanCount(1)), findsOneWidget);
      // The loop runs again.
      expect(rig.camera.streaming, isTrue);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets(
      'the same top mug on two frames is sure, even when the auto-add rule '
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
        await rig.feed(tester, 800);
        expect(strip, findsOneWidget);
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
      expect(rig.analyzer.photoCuts, 0, reason: 'only when asked for');
      await addOwn(tester, 'alpha');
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
      await addOwn(tester, 'alpha');
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf('alpha')?.photo != null,
        reason: 'the baked photo',
      );
      expect(rig.analyzer.photoCuts, 1);
      expect(identical(rig.pipeline.lastBakeInput, cut), isTrue);
      await tester.pump(const Duration(seconds: 5));
    });

    for (final pictures in [true, false]) {
      testWidgets('a box-crop look whose full cut fails says the own photo '
          'could not be used (catalog pictures: $pictures)', (tester) async {
        AppConfig.debugCatalogPictures = pictures;
        addTearDown(() => AppConfig.debugCatalogPictures = null);
        final said = pictures
            ? Strings.scanOwnPhotoFailed
            : Strings.scanOwnPhotoFailedNoPicture;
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
        ], images: pictures ? picturesOf({'alpha'}) : null);
        await rig.feed(tester, 1600);
        await addOwn(tester, 'alpha');
        await pumpUntil(
          tester,
          () => find.text(said).evaluate().isNotEmpty,
          reason: 'the notice',
        );
        expect(rig.store.value.entryOf('alpha'), isNotNull);
        expect(rig.store.value.entryOf('alpha')?.photo, isNull);
        expect(rig.pipeline.lastBakeInput, isNull);
        await tester.pump(const Duration(seconds: 5));
      });
    }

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

    testWidgets('a clear look shows its three likeliest at once, best first', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      expect(rig.analyzer.calls, 1);
      expect(base.sheet, findsNothing);
      expect(strip, findsOneWidget);
      expect(stripMug('delta'), findsNothing);
      double left(String id) => tester.getTopLeft(stripMug(id)).dx;
      expect(left('alpha'), lessThan(left('gamma')));
      expect(left('gamma'), lessThan(left('beta')));
      expect(more, findsOneWidget);
      expect(again, findsOneWidget);
      expect(search, findsOneWidget);
      // Frozen: frames that arrive are not looked at.
      await rig.feed(tester, 1200);
      expect(rig.analyzer.calls, 1);
      await tester.tap(again);
      await tester.pumpAndSettle();
      expect(strip, findsNothing);
      expect(rig.store.value.entryOf('alpha'), isNull);
      expect(rig.camera.streaming, isTrue);
      // The sure mug is turned down: the others come up.
      await rig.feed(tester, 4000);
      expect(strip, findsOneWidget);
      expect(stripMug('alpha'), findsNothing);
    });

    testWidgets('an undone mug is left out until it has been away', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await pick(tester, rig, 'alpha');
      await tester.pump();
      await tester.tap(base.undo);
      await tester.pumpAndSettle();
      expect(base.choice('alpha'), findsOneWidget);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      await rig.feed(tester, 2400);
      expect(find.text(Strings.scanNext), findsNothing);
      expect(strip, findsOneWidget);
      expect(stripMug('alpha'), findsNothing);
      // More leaves it out too.
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(base.choice('alpha'), findsNothing);
      expect(base.choice('gamma'), findsOneWidget);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      await rig.feedEmpty(tester, 2400);
      await rig.feed(tester, 1200);
      expect(stripMug('alpha'), findsOneWidget);
    });

    testWidgets('a pick of another mug than the first adds that one', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await pick(tester, rig, 'beta');
      expect(rig.store.value.entryOf('beta')!.photo, isNull);
      expect(rig.store.value.isOwned('alpha'), isFalse);
      // The phone learned nothing, and the camera still reads alpha: it is
      // the mug just handled, so it is not offered again while it stays.
      await rig.feed(tester, 6000);
      expect(strip, findsNothing);
      expect(find.text(Strings.scanNext), findsOneWidget);
      // Away and back, it is offered again.
      await rig.feedEmpty(tester, 2400);
      await rig.feed(tester, 1200);
      expect(stripMug('alpha'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('More lists the top 5 of a sure look', (tester) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(base.sheet, findsOneWidget);
      for (final id in ['alpha', 'gamma', 'beta', 'delta']) {
        expect(base.choice(id), findsOneWidget);
      }
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(base.sheet, findsNothing);
      expect(rig.camera.streaming, isTrue);
    });

    testWidgets('an owned mug says so in the strip and the list', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final rig = await openLive(
        tester,
        [always(matched(clear()))],
        entries: {'gamma': base.owned()},
      );
      await rig.feed(tester, 800);
      expect(
        find.descendant(
          of: stripMug('gamma'),
          matching: find.text(Strings.youHaveIt),
        ),
        findsOneWidget,
      );
      expect(find.text(Strings.youHaveIt), findsOneWidget);
      expect(
        find.bySemanticsLabel('Gamma Mug, ${Strings.youHaveIt}'),
        findsOneWidget,
      );
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: base.choice('gamma'),
          matching: find.text(Strings.youHaveIt),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('the own-photo tick is a 48 dp switch, off each time', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(tester.getSize(ownToggle).height, greaterThanOrEqualTo(48));
      Tristate toggled() => tester
          .getSemantics(find.bySemanticsLabel(Strings.scanOwnPhoto))
          .flagsCollection
          .isToggled;
      expect(toggled(), Tristate.isFalse);
      await tester.tap(ownToggle);
      await tester.pump();
      expect(toggled(), Tristate.isTrue);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      // The sure mug was turned down, so the others take the unsure rule.
      await rig.feed(tester, 4000);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(toggled(), Tristate.isFalse);
      handle.dispose();
    });

    testWidgets('Search finds any mug by name and adds it', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(withLook(clear()))),
      ], matcher: learner);
      await rig.feed(tester, 800);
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
      // All of them are by name: the catalog has gamma before delta.
      await tester.enterText(
        find.byKey(const ValueKey('scan-search-field')),
        'mug',
      );
      await tester.pumpAndSettle();
      double top(String id) =>
          tester.getTopLeft(find.byKey(ValueKey('scan-search-$id'))).dy;
      expect(top('delta'), lessThan(top('gamma')));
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

    for (final (what, typed, id) in [
      ('a year', '2010', 'beta'),
      ('a name without its accents', 'bla', 'epsilon'),
      ('a series', 'acorn', 'beta'),
      ('a name with one wrong letter', 'gamna', 'gamma'),
    ]) {
      testWidgets('the search finds $what', (tester) async {
        final handle = tester.ensureSemantics();
        final rig = await openLive(
          tester,
          [always(matched(clear()))],
          catalog: Catalog.fromJson({
            'version': 1,
            'mugs': [
              for (final mug in fixtureCatalog().mugs) mug.toJson(),
              {'id': 'epsilon', 'name': 'Blå'},
            ],
          }),
        );
        await rig.feed(tester, 800);
        await tester.tap(search);
        await tester.pumpAndSettle();
        expect(find.text(Strings.findHint), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('scan-search-field')),
          typed,
        );
        await tester.pumpAndSettle();
        final hit = find.byKey(ValueKey('scan-search-$id'));
        expect(hit, findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('scan-search-') &&
                w is PencilCard &&
                w.onTap != null,
          ),
          findsOneWidget,
        );
        expect(
          find.text(Strings.closeNames),
          typed == 'gamna' ? findsOneWidget : findsNothing,
        );
        if (id == 'beta') {
          final meta = Strings.mugMeta(2010, 'Acorn')!;
          expect(
            find.descendant(of: hit, matching: find.text(meta)),
            findsOneWidget,
          );
          expect(find.bySemanticsLabel('Beta Mug, $meta'), findsOneWidget);
        }
        handle.dispose();
      });
    }

    testWidgets('Back in the search goes back to the live loop', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(search);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('scan-search-back')));
      await tester.pumpAndSettle();
      expect(searchSheet, findsNothing);
      expect(rig.camera.streaming, isTrue);
      expect(rig.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('the strip is read out, and each mug is a button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      final title = tester.getSemantics(find.text(Strings.scanMaybe));
      expect(title.flagsCollection.isLiveRegion, isTrue);
      expect(find.bySemanticsLabel('Alpha Mug, 2001'), findsOneWidget);
      handle.dispose();
    });
  });

  group('the shutter and the gallery list first too', () {
    testWidgets('a sure shot lists the mugs; the own photo keeps the shot', (
      tester,
    ) async {
      final w = await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
      );
      await base.shoot(tester);
      expect(base.sheet, findsOneWidget);
      expect(w.store.value.entryOf('alpha'), isNull);
      await tester.tap(ownToggle);
      await tester.pump();
      await tester.tap(base.choice('alpha'));
      await tester.pumpAndSettle();
      await base.waitCount(tester, 1);
      expect(w.store.value.isOwned('alpha'), isTrue);
      expect(w.photoFile('alpha'), isTrue);
      expect(base.sheet, findsNothing);
      expect(base.chip, findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a pick on a shot adds the catalog picture', (tester) async {
      final w = await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
      );
      await base.shoot(tester);
      await tester.tap(base.choice('beta'));
      await tester.pumpAndSettle();
      await base.waitCount(tester, 1);
      expect(w.store.value.isOwned('beta'), isTrue);
      expect(w.photoFile('beta'), isFalse);
      expect(w.store.value.entryOf('alpha'), isNull);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a sure gallery photo lists the mugs too', (tester) async {
      final w = await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
      );
      w.picked = File('${w.docs.path}/g.jpg')..writeAsBytesSync(tinyPng());
      await tester.tap(base.gallery);
      await letPhotoRun(tester);
      expect(base.sheet, findsOneWidget);
      expect(w.store.value.entryOf('alpha'), isNull);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(w.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('an unsure shot goes to the list', (tester) async {
      await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([
          base.unsure(['beta', 'alpha']),
        ]),
      );
      await base.shoot(tester);
      expect(base.sheet, findsOneWidget);
    });
  });

  group('nothing is added without a tap', () {
    testWidgets('even a strict match waits for the tap', (tester) async {
      final rig = await openLive(tester, [always(matched(strict('alpha')))]);
      await rig.feed(tester, 1600);
      expect(strip, findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      expect(rig.store.value.entryOf('alpha'), isNull);
    });

    testWidgets('Undo of a live add opens the likely mugs, not a dead end '
        '(review of 0b4eb38)', (tester) async {
      final rig = await openLive(tester, [always(matched(strict('alpha')))]);
      await rig.feed(tester, 1600);
      await pick(tester, rig, 'alpha');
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
      // The camera frame is gone: no own photo from this list.
      expect(ownToggle, findsNothing);
      expect(rig.camera.streaming, isFalse);
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(rig.camera.streaming, isTrue);
    });

    testWidgets('there is no bake and no second match before the tap', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      expect(strip, findsOneWidget);
      expect(rig.matcher.calls, 0);
      expect(rig.pipeline.baked, 0);
    });
  });

  group('after an add', () {
    testWidgets('the same mug is not offered again while it stays', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      await pick(tester, rig, 'alpha');
      await rig.feed(tester, 6000);
      expect(strip, findsNothing);
      expect(find.text(Strings.scanNext), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('one missed look at a mug left standing frees nothing', (
      tester,
    ) async {
      var missNext = false;
      FrameOutcome look() {
        if (!missNext) return matched(run('alpha'));
        missNext = false;
        return const FrameEmpty(FrameTimings(), 'refused');
      }

      final rig = await openLive(tester, [look]);
      await rig.feed(tester, 1600);
      await pick(tester, rig, 'alpha');
      await rig.feed(tester, 800);
      // The next look, the slow recheck of the still scene, misses the mug.
      missNext = true;
      await rig.feed(tester, 10000);
      expect(missNext, isFalse, reason: 'the miss happened');
      expect(strip, findsNothing);
      expect(find.text(Strings.scanNext), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('after 1.5 s of empty outline it comes back as a copy', (
      tester,
    ) async {
      final alpha = matched(strict('alpha'));
      final rig = await openLive(tester, [always(alpha)]);
      await rig.feed(tester, 1600);
      await pick(tester, rig, 'alpha');
      await tester.pump();
      expect(rig.store.value.entryOf('alpha')!.duplicates, 0);
      // The mug leaves: empty frames for 2 s, then it comes back.
      await rig.feedEmpty(tester, 2000);
      expect(find.text(Strings.scanHint), findsOneWidget);
      await rig.feed(tester, 1600);
      await tester.tap(stripMug('alpha'));
      await tester.pump();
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
      expect(strip, findsOneWidget);
      final asked = frames.last;
      await tester.tap(stripMug('alpha'));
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

    testWidgets('the time to the first strip starts with the new mug, not with '
        'the one just added', (tester) async {
      final d = CaptureDiagnostics();
      var next = false;
      final rig = await openLive(tester, [
        () => matched(strict(next ? 'gamma' : 'alpha')),
      ], diagnostics: d);
      Future<void> realTime(int ms) => tester.runAsync(
        () => Future<void>.delayed(Duration(milliseconds: ms)),
      );
      int firstStrip() => int.parse(
        RegExp(r'first strip at (\d+) ms')
            .allMatches(d.events.join('\n'))
            .last
            .group(1)!,
      );
      await rig.feed(tester, 1200);
      await pick(tester, rig, 'alpha');
      await tester.pumpAndSettle();
      // Alpha still stands there and is looked at for a while.
      await rig.feed(tester, 4000);
      await realTime(3000);
      next = true;
      await rig.feed(tester, 8000);
      expect(strip, findsOneWidget);
      expect(firstStrip(), lessThan(3000));
      await tester.pump(const Duration(seconds: 5));
    });

    for (final answer in ['sure', 'none', 'unsure']) {
      testWidgets('a gallery photo of another mug ($answer) does not bring '
          'back the mug that still stands there', (tester) async {
        final docs = Directory.systemTemp.createTempSync('scan-gallery');
        addTearDown(() => docs.deleteSync(recursive: true));
        final photo = File('${docs.path}/g.jpg')..writeAsBytesSync(tinyPng());
        final rig = await openLive(
          tester,
          [always(matched(strict('alpha')))],
          matcher: base.ScriptedMatcher([
            if (answer == 'unsure')
              base.unsure(['gamma', 'beta'])
            else
              base.sure('gamma'),
          ]),
          pickPhoto: () async => photo,
        );
        await rig.feed(tester, 1200);
        await pick(tester, rig, 'alpha');
        await tester.pumpAndSettle();
        await rig.feed(tester, 1600);
        expect(strip, findsNothing);

        await tester.tap(base.gallery);
        await letPhotoRun(tester);
        if (answer == 'none') {
          await tester.tap(base.none);
        } else {
          await tester.tap(base.choice('gamma'));
          await tester.pump();
          await pumpUntil(
            tester,
            () => rig.store.value.isOwned('gamma'),
            reason: 'the gallery add',
          );
        }
        await tester.pumpAndSettle();
        await rig.feed(tester, 3600);
        expect(strip, findsNothing);
        await tester.pump(const Duration(seconds: 5));
      });
    }

    testWidgets('a short empty moment does not free the mug', (tester) async {
      final rig = await openLive(tester, [always(matched(strict('alpha')))]);
      await rig.feed(tester, 1600);
      await pick(tester, rig, 'alpha');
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
      expect(strip, findsNothing);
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

    testWidgets('a tap on the sure mug keeps the look', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(withLook(run('alpha')))),
      ], matcher: learner);
      await rig.feed(tester, 1600);
      await pick(tester, rig, 'alpha');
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

    testWidgets('a pick of another mug, when sure from an own reference, drops '
        'that reference (review M2)', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(own(0.97))),
      ], matcher: learner);
      await rig.feed(tester, 1200);
      await pick(tester, rig, 'beta');
      expect(learner.log, ['forget alpha', 'learn beta']);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a pick in the search does the same', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(own(0.97))),
      ], matcher: learner);
      await rig.feed(tester, 1200);
      await tester.tap(search);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('scan-search-field')),
        'delta',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('scan-search-delta')));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('delta'),
        reason: 'the add',
      );
      expect(learner.log, ['forget alpha', 'learn delta']);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets(
      'a pick of another mug on a catalog-sure look forgets nothing',
      (tester) async {
        final learner = Learner();
        final rig = await openLive(tester, [
          always(matched(withLook(run('alpha')))),
        ], matcher: learner);
        await rig.feed(tester, 1600);
        await pick(tester, rig, 'beta');
        expect(learner.log, ['learn beta']);
        await tester.pump(const Duration(seconds: 5));
      },
    );

    testWidgets('Scan again forgets nothing', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(own(0.97))),
      ], matcher: learner);
      await rig.feed(tester, 1200);
      await tester.tap(again);
      await tester.pumpAndSettle();
      expect(learner.log, isEmpty);
    });

    for (final (score, log) in [
      (0.96, <String>[]),
      (0.93, ['learn alpha']),
    ]) {
      testWidgets('a tap on a look at $score of an own reference keeps '
          '${log.isEmpty ? 'no near-copy' : 'the new angle'} (review M3)', (
        tester,
      ) async {
        final learner = Learner();
        final rig = await openLive(tester, [
          always(matched(own(score))),
        ], matcher: learner);
        await rig.feed(tester, 1200);
        await pick(tester, rig, 'alpha');
        expect(learner.log, log);
        await tester.pump(const Duration(seconds: 5));
      });
    }

    testWidgets('a photo sure from an own reference: a pick of another drops '
        'it (review M8)', (tester) async {
      final learner = Learner();
      learner.answers[0] = own(0.97);
      final rig = await openLive(tester, [
        always(const FrameEmpty(FrameTimings(), 'x')),
      ], matcher: learner);
      await base.shoot(tester);
      await tester.tap(base.choice('beta'));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned('beta'),
        reason: 'the add',
      );
      expect(learner.log, ['forget alpha']);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('a sure look that was wrong', () {
    MatchResult clear() => withLook(
      const MatchResult(
        top: [
          MatchCandidate('alpha', 0.9),
          MatchCandidate('gamma', 0.7),
          MatchCandidate('beta', 0.65),
        ],
        autoAdd: false,
      ),
    );

    /// Sure of alpha from the phone's own reference.
    MatchResult own() => withLook(
      const MatchResult(
        top: [
          MatchCandidate('alpha', 0.97, personal: true),
          MatchCandidate('beta', 0.6),
          MatchCandidate('gamma', 0.5),
        ],
        autoAdd: false,
      ),
    );

    Future<void> undoAdd(WidgetTester tester, Rig rig, String id) async {
      await tester.tap(base.undo);
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.entryOf(id) == null,
        reason: 'the undo',
      );
      await tester.pumpAndSettle();
    }

    Future<void> choose(WidgetTester tester, Rig rig, String id) async {
      await tester.tap(base.choice(id));
      await tester.pump();
      await pumpUntil(
        tester,
        () => rig.store.value.isOwned(id),
        reason: 'the add of $id',
      );
    }

    testWidgets('Undo keeps the dropped own reference again', (tester) async {
      final learner = Learner();
      final rig = await openLive(tester, [
        always(matched(own())),
      ], matcher: learner);
      await rig.feed(tester, 1200);
      await pick(tester, rig, 'beta');
      await tester.pump();
      await undoAdd(tester, rig, 'beta');
      expect(learner.log, [
        'forget alpha',
        'learn beta',
        'unlearn beta',
        'learn alpha',
      ]);
      expect(learner.vectors.last, same(learner.dropped));
      await choose(tester, rig, 'alpha');
      expect(learner.log.where((l) => l == 'forget alpha'), hasLength(1));
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('a declined copy drops no own reference', (tester) async {
      final learner = Learner();
      final rig = await openLive(
        tester,
        [always(matched(own()))],
        entries: {'beta': base.owned()},
        matcher: learner,
      );
      await rig.feed(tester, 1200);
      await tester.tap(stripMug('beta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.scanHaveNo));
      await tester.pumpAndSettle();
      expect(learner.log, isEmpty);
    });

    testWidgets('Scan again on a still mug leaves the sure mug out', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(again);
      await tester.pumpAndSettle();
      await rig.feed(tester, 4000);
      expect(strip, findsOneWidget);
      expect(stripMug('alpha'), findsNothing);
      // Away and back, it is offered again.
      await tester.tap(again);
      await tester.pumpAndSettle();
      await rig.feedEmpty(tester, 2400);
      await rig.feed(tester, 1200);
      expect(stripMug('alpha'), findsOneWidget);
    });

    testWidgets('"None of these" on a still mug leaves the sure mug out', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(base.none);
      await tester.pumpAndSettle();
      await rig.feed(tester, 4000);
      expect(strip, findsOneWidget);
      expect(stripMug('alpha'), findsNothing);
    });

    for (final gap in [0, 800]) {
      testWidgets('the sure mug that was not picked, read again after $gap ms: '
          'offered after a gap, held back with none', (tester) async {
        final rig = await openLive(tester, [
          always(matched(clear())),
        ], matcher: Learner());
        await rig.feed(tester, 800);
        await pick(tester, rig, 'beta');
        await tester.pump();
        if (gap > 0) await rig.feedEmpty(tester, gap);
        await rig.feed(tester, 1600);
        expect(stripMug('alpha'), gap > 0 ? findsOneWidget : findsNothing);
        await tester.pump(const Duration(seconds: 12));
      });
    }

    testWidgets('nothing is looked at while the pick is being saved, and the '
        'same mug does not bring the strip back', (tester) async {
      final learner = Learner()..saving = Completer<void>();
      var seen = clear();
      final rig = await openLive(tester, [
        () => matched(seen),
      ], matcher: learner);
      await rig.feed(tester, 800);
      await pick(tester, rig, 'beta');
      await tester.pumpAndSettle();
      final looks = rig.analyzer.calls;
      await rig.feed(tester, 2000);
      expect(rig.analyzer.calls, looks);
      // Saved: the camera reads the same mug as beta now.
      seen = withLook(run('beta'));
      learner.saving!.complete();
      await tester.pumpAndSettle();
      await rig.feed(tester, 4000);
      expect(rig.analyzer.calls, greaterThan(looks));
      expect(strip, findsNothing);
      expect(find.text(Strings.scanNext), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('the list after Undo still knows the sure mug', (tester) async {
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      await pick(tester, rig, 'beta');
      await tester.pump();
      await undoAdd(tester, rig, 'beta');
      await choose(tester, rig, 'gamma');
      // Sure of alpha, the user said gamma, nothing learned: both are dealt
      // with.
      await rig.feed(tester, 4000);
      expect(strip, findsNothing);
      expect(find.text(Strings.scanNext), findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
    });

    testWidgets('Undo with the next mug\'s strip showing only undoes', (
      tester,
    ) async {
      var id = 'alpha';
      final rig = await openLive(tester, [() => matched(strict(id))]);
      await rig.feed(tester, 800);
      await pick(tester, rig, 'alpha');
      id = 'gamma';
      await rig.feed(tester, 1200);
      expect(stripMug('gamma'), findsOneWidget);
      await undoAdd(tester, rig, 'alpha');
      expect(base.sheet, findsNothing);
      expect(stripMug('gamma'), findsOneWidget);
    });

    testWidgets('the Undo chip stays usable for its whole time while the next '
        'strip shows', (tester) async {
      var id = 'alpha';
      final rig = await openLive(tester, [() => matched(strict(id))]);
      await rig.feed(tester, 800);
      await pick(tester, rig, 'alpha');
      id = 'gamma';
      await rig.feed(tester, 1200);
      expect(stripMug('gamma'), findsOneWidget);
      await tester.pump(MotionSpecs.noteHoldUndo - const Duration(seconds: 1));
      expect(base.undo.hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(base.chip, findsNothing);
      expect(stripMug('gamma'), findsOneWidget);
    });

    testWidgets('the strip shows the year and says the first name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final rig = await openLive(tester, [always(matched(clear()))]);
      await rig.feed(tester, 800);
      expect(
        find.descendant(of: stripMug('alpha'), matching: find.text('2001')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('${Strings.scanMaybe} Alpha Mug'),
        findsOneWidget,
      );
      handle.dispose();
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

    testWidgets('a look that ends after the strip came is dropped', (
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
      expect(strip, findsOneWidget);
      late.complete(matched(run('gamma')));
      await tester.pump();
      // Still the first strip, for alpha.
      expect(stripMug('alpha'), findsOneWidget);
      expect(stripMug('gamma'), findsNothing);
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
      expect(strip, findsOneWidget);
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
      expect(strip, findsNothing);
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

    testWidgets('a message gives way to the strip', (tester) async {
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
      expect(strip, findsOneWidget);
      expect(find.text(Strings.scanRefused), findsNothing);
      await tester.tap(again);
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanRefused), findsNothing);
    });

    testWidgets('a phone that cannot cut out goes on without the cut-out', (
      tester,
    ) async {
      late final Rig rig;
      rig = await openLive(tester, [
        () => rig.analyzer.withoutCutout
            ? FrameMatched(const FrameTimings(), strict('alpha'), boxCrop)
            : const FrameUnavailable(FrameTimings()),
      ]);
      await rig.feed(tester, 800);
      expect(rig.analyzer.withoutCutout, isTrue);
      expect(rig.camera.streaming, isTrue);
      expect(find.byKey(const ValueKey('scan-find')), findsOneWidget);
      await rig.feed(tester, 1200);
      expect(strip, findsOneWidget);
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
      // Neither with the cut-out nor without it.
      await rig.feed(tester, 1200);
      expect(find.text(Strings.scanLiveBroken), findsOneWidget);
      there = true;
      await tester.pump(const Duration(seconds: 6));
      await rig.feed(tester, 1200);
      expect(strip, findsOneWidget);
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
      expect(strip, findsOneWidget);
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
        await pick(tester, rig, 'alpha');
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

  group('a photo that cannot be opened or kept is told', () {
    String lost() => AppConfig.catalogPictures
        ? Strings.scanOwnPhotoFailed
        : Strings.scanOwnPhotoFailedNoPicture;

    testWidgets('a gallery that cannot be opened', (tester) async {
      await openLive(tester, [
        always(matched(run('alpha'))),
      ], pickPhoto: () async => throw Exception('no gallery'));
      await tester.tap(base.gallery);
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanGalleryFailed), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('with no pictures on the phone it names none', (tester) async {
      AppConfig.debugCatalogPictures = true;
      addTearDown(() => AppConfig.debugCatalogPictures = null);
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      rig.pipeline.result = FakePipeline.refused();
      await rig.feed(tester, 1600);
      await addOwn(tester, 'alpha');
      await pumpUntil(
        tester,
        () => find
            .text(Strings.scanOwnPhotoFailedNoPicture)
            .evaluate()
            .isNotEmpty,
        reason: 'the notice',
      );
      expect(find.text(Strings.scanOwnPhotoFailed), findsNothing);
      await tester.pump(const Duration(seconds: 9));
    });

    for (final how in ['the bake', 'the save']) {
      testWidgets('$how fails: the mug is added, and it says so', (
        tester,
      ) async {
        final rig = await openLive(tester, [
          always(matched(run('alpha'))),
        ], images: picturesOf({'alpha'}));
        if (how == 'the bake') {
          rig.pipeline.result = FakePipeline.refused();
        } else {
          // A file where the photos' folder should be: nothing can be written.
          File('${rig.docs.path}/photos').writeAsStringSync('');
        }
        await rig.feed(tester, 1600);
        await addOwn(tester, 'alpha');
        await pumpUntil(
          tester,
          () => find.text(lost()).evaluate().isNotEmpty,
          reason: 'the notice',
        );
        expect(rig.store.value.entryOf('alpha')!.mark, Mark.owned);
        expect(rig.store.value.entryOf('alpha')!.photo, isNull);
        await tester.pump(const Duration(seconds: 9));
      });
    }

    testWidgets('nothing is said when Undo came during the bake', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      rig.pipeline
        ..result = FakePipeline.refused()
        ..bakeDelay = const Duration(seconds: 1);
      await rig.feed(tester, 1600);
      await addOwn(tester, 'alpha');
      await pumpUntil(
        tester,
        () => base.chip.evaluate().isNotEmpty,
        reason: 'the Undo chip',
      );
      await tester.tap(base.undo);
      await tester.pump(const Duration(seconds: 2));
      expect(rig.pipeline.baked, 1);
      // Undo opens the choice sheet, which hides any notice. Close it, and
      // look while a notice would still be up.
      await tester.tap(base.none);
      await tester.pump(const Duration(milliseconds: 500));
      expect(base.none, findsNothing);
      expect(find.text(lost()), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('nothing is said when the mug already had a photo', (
      tester,
    ) async {
      final rig = await openLive(
        tester,
        [always(matched(run('alpha')))],
        entries: {'alpha': base.owned().withPhoto('photos/alpha.png', 1)},
      );
      rig.pipeline.result = FakePipeline.refused();
      await rig.feed(tester, 1600);
      await addOwn(tester, 'alpha');
      await tester.pumpAndSettle();
      await tester.tap(find.text(Strings.scanHaveYes));
      await pumpUntil(
        tester,
        () => rig.pipeline.baked == 1,
        reason: 'the bake',
      );
      await tester.pumpAndSettle();
      expect(find.text(lost()), findsNothing);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('Done stays on the page when the bake it waits for fails', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(matched(run('alpha'))),
      ], images: picturesOf({'alpha'}));
      rig.pipeline
        ..result = FakePipeline.refused()
        ..bakeDelay = const Duration(seconds: 1);
      await rig.feed(tester, 1600);
      await addOwn(tester, 'alpha');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(base.done);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(ScanScreen), findsOneWidget);
      expect(find.text(lost()), findsOneWidget);
      // The next tap leaves.
      await tester.tap(base.done);
      await untilGone(tester);
    });
  });

  group('closing', () {
    testWidgets('two taps on close while a bake runs pop only once', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      rig.pipeline.bakeDelay = const Duration(milliseconds: 300);
      await rig.feed(tester, 1600);
      await addOwn(tester, 'alpha');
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
      await addOwn(tester, 'alpha');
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
      await addOwn(tester, 'alpha');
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

    testWidgets('Back closes the search first, then the camera', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(searchSheet, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(searchSheet, findsNothing);
      expect(find.byType(ScanScreen), findsOneWidget);
      expect(rig.camera.streaming, isTrue);
      await tester.binding.handlePopRoute();
      await untilGone(tester);
    });

    testWidgets('Back with the list open does what "None of these" does', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(strict('alpha')))]);
      await rig.feed(tester, 800);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(base.none, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(base.none, findsNothing);
      expect(find.byType(ScanScreen), findsOneWidget);
      // The sure mug is turned down, as with the button.
      await rig.feed(tester, 4000);
      expect(strip, findsOneWidget);
      expect(stripMug('alpha'), findsNothing);
    });

    testWidgets('Back with only the strip showing leaves the camera', (
      tester,
    ) async {
      final rig = await openLive(tester, [always(matched(run('alpha')))]);
      await rig.feed(tester, 1600);
      expect(strip, findsOneWidget);
      await tester.binding.handlePopRoute();
      await untilGone(tester);
      expect(base.ghost, findsOneWidget);
    });

    testWidgets('Back with nothing open leaves the camera', (tester) async {
      await openLive(tester, [always(matched(run('alpha')))]);
      await tester.binding.handlePopRoute();
      await untilGone(tester);
      expect(base.ghost, findsOneWidget);
    });
  });

  group('the stream and the busy screen', () {
    testWidgets(
      'a tap on an owned mug does not restart the stream behind the question',
      (tester) async {
        final rig = await openLive(
          tester,
          [always(matched(run('alpha')))],
          entries: {'alpha': base.owned()},
        );
        await rig.feed(tester, 1600);
        expect(rig.camera.frameStarts, 1);
        await tester.tap(stripMug('alpha'));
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
    testWidgets('a sure mug that is not in the catalog is skipped', (
      tester,
    ) async {
      final rig = await openLive(tester, [
        always(matched(run('not-in-the-catalog'))),
      ]);
      await rig.feed(tester, 800);
      expect(rig.analyzer.calls, greaterThan(0));
      await rig.feed(tester, 400);
      expect(strip, findsNothing);
      await rig.feed(tester, 1200);
      expect(stripMug('not-in-the-catalog'), findsNothing);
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
        await rig.feed(tester, 1600);
        expect(strip, findsOneWidget);
      },
    );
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
      'frames go through the worker, the cut and the match to the strip',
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
        while (strip.evaluate().isEmpty) {
          if (clock.elapsed > const Duration(seconds: 40)) {
            throw TestFailure('No strip after the real analysis.');
          }
          at += 400;
          rig.camera.emit(mugOnWhite(at));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump();
        }
        // The scripted matcher passes the strict rule: one look is enough.
        expect(rig.matcher.calls, greaterThanOrEqualTo(1));
        expect(find.text('Alpha Mug'), findsWidgets);
        // Leaving while a look may be running ends cleanly.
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
