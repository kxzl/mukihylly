import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/fake_mug_matcher.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/models/collection_entry.dart';
import 'package:mukihylly/data/photo_picker.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fixture_catalog.dart';
import '../../helpers/wait_for.dart';
import 'scan_screen_test.dart' as base;

/// A camera whose shot waits for the test.
class SlowShotCamera extends FakeCameraGateway {
  final Completer<String> shot = Completer<String>();

  @override
  Future<String> takePicture() {
    shots++;
    return shot.future;
  }
}

/// A pipeline whose cut-out waits for the test (or throws).
class SlowPipeline extends FakePipeline {
  SlowPipeline({super.result});

  final Completer<PhotoResult> gate = Completer<PhotoResult>();
  bool useGate = true;
  Object? throws;

  @override
  Future<PhotoResult> makeStandard(File photo, {required String seedName}) {
    made++;
    lastSeed = seedName;
    final error = throws;
    if (error != null) return Future<PhotoResult>.error(error);
    return useGate ? gate.future : Future.value(result);
  }
}

/// A matcher whose answer waits for the test.
class GatedMatcher implements MugMatcher {
  final Completer<MatchResult> answer = Completer<MatchResult>();
  int calls = 0;

  @override
  Future<MatchResult> match(Uint8List cutout) {
    calls++;
    return answer.future;
  }

  @override
  Future<void> dispose() async {}
}

class Rig {
  Rig(this.world, this.camera, this.pipeline, this.picker);

  final base.World world;
  final FakeCameraGateway camera;
  final FakePipeline pipeline;

  /// What the gallery picker does; null picks nothing.
  Future<File?> Function() picker;
}

/// Opens the scan screen with the given camera, pipeline and matcher.
Future<Rig> openRig(
  WidgetTester tester, {
  required MugMatcher matcher,
  FakeCameraGateway? camera,
  FakePipeline? pipeline,
  Map<String, CollectionEntry>? entries,
}) async {
  final world = base.World(matcher, entries: entries);
  addTearDown(world.dispose);
  final cam = camera ?? FakeCameraGateway();
  final pipe = pipeline ?? world.pipeline;
  late final Rig rig;
  rig = Rig(world, cam, pipe, () async => world.picked);
  tester.view
    ..physicalSize = const Size(822, 1782)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: world.store,
      capture: CaptureServices(
        photos: world.photos,
        pipeline: pipe,
        camera: () => cam,
        pickPhoto: () => rig.picker(),
      ),
      matcher: matcher,
    ),
  );
  await tester.pumpAndSettle();
  await base.openScan(tester);
  return rig;
}

File aPhoto(base.World w, String name) =>
    File('${w.docs.path}/$name')..writeAsBytesSync(tinyPng());

/// Lets real async work run a moment, then draws.
Future<void> letRun(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 30)),
  );
  await tester.pumpAndSettle();
}

final Finder working = find.byKey(const ValueKey('scan-working'));
final Finder notice = find.byKey(const ValueKey('scan-notice'));
final Finder hint = find.byKey(const ValueKey('scan-hint'));

void main() {
  group('the camera is off and the gallery is on', () {
    testWidgets('a refused photo says so', (tester) async {
      final matcher = base.ScriptedMatcher([base.sure('alpha')]);
      final rig = await openRig(
        tester,
        matcher: matcher,
        camera: FakeCameraGateway(
          openFailure: const CameraGatewayException(
            CameraFailure.permissionDenied,
          ),
        ),
        pipeline: FakePipeline(result: FakePipeline.refused()),
      );
      rig.world.picked = aPhoto(rig.world, 'p.jpg');

      await tester.tap(base.gallery);
      await letRun(tester);

      expect(find.text(Strings.scanRefused), findsOneWidget);
      expect(notice, findsOneWidget);
      expect(matcher.calls, 0);
      expect(rig.world.store.value.entries, isEmpty);
    });

    testWidgets('closing the gallery does not ask for the camera again', (
      tester,
    ) async {
      final rig = await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        camera: FakeCameraGateway(
          openFailure: const CameraGatewayException(
            CameraFailure.permissionDenied,
          ),
        ),
      );
      final picked = Completer<File?>();
      rig.picker = () => picked.future;
      await tester.tap(base.gallery);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      picked.complete(null);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(rig.camera.opens, 1);
      expect(find.byKey(const ValueKey('capture-problem')), findsOneWidget);
    });

    testWidgets('says that the photo is fetched, and that it did not come', (
      tester,
    ) async {
      addTearDown(() => fetchingPhoto.value = false);
      final rig = await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        camera: FakeCameraGateway(
          openFailure: const CameraGatewayException(
            CameraFailure.permissionDenied,
          ),
        ),
      );
      final picked = Completer<File?>();
      rig.picker = () => picked.future;
      await tester.tap(base.gallery);
      fetchingPhoto.value = true;
      await tester.pump();
      expect(find.text(Strings.fetchingPhoto), findsOneWidget);

      fetchingPhoto.value = false;
      picked.completeError(PlatformException(code: 'stalled'));
      await tester.pumpAndSettle();
      expect(find.text(Strings.fetchingPhoto), findsNothing);
      expect(find.text(Strings.photoStalled), findsOneWidget);
    });

    testWidgets('shows that it is working, and that nothing was found', (
      tester,
    ) async {
      final slow = SlowPipeline();
      final matcher = base.ScriptedMatcher([
        const MatchResult(top: [], autoAdd: false),
      ]);
      final rig = await openRig(
        tester,
        matcher: matcher,
        camera: FakeCameraGateway(
          openFailure: const CameraGatewayException(CameraFailure.noCamera),
        ),
        pipeline: slow,
      );
      rig.world.picked = aPhoto(rig.world, 'p.jpg');

      await tester.tap(base.gallery);
      await letRun(tester);
      expect(working, findsOneWidget);
      expect(find.text(Strings.scanLooking), findsOneWidget);
      // Gallery waits while the scan runs.
      final button = tester.widget<PencilButton>(
        find.byKey(const ValueKey('scan-gallery')),
      );
      expect(button.onPressed, isNull);

      slow.gate.complete(PhotoReady(tinyPng(), cutout: true));
      await letRun(tester);
      expect(working, findsNothing);
      expect(find.text(Strings.scanNoMatch), findsOneWidget);
    });

    testWidgets('a good photo is added, with the catalog picture', (
      tester,
    ) async {
      final matcher = base.ScriptedMatcher([base.sure('alpha')]);
      final rig = await openRig(
        tester,
        matcher: matcher,
        camera: FakeCameraGateway(
          openFailure: const CameraGatewayException(CameraFailure.error),
        ),
      );
      rig.world.picked = aPhoto(rig.world, 'p.jpg');
      await tester.tap(base.gallery);
      await letRun(tester);
      await base.waitCount(tester, 1);

      final entry = rig.world.store.value.entryOf('alpha')!;
      expect(entry.mark, Mark.owned);
      // The own photo is kept only with "Add with my own photo".
      expect(entry.photo, isNull);
      expect(rig.world.photoFile('alpha'), isFalse);
      await tester.pump(const Duration(seconds: 5));
    });
  });

  group('one scan at a time', () {
    testWidgets('Gallery, the shutter and Done wait while the shot is taken', (
      tester,
    ) async {
      final cam = SlowShotCamera();
      final matcher = base.ScriptedMatcher([base.sure('alpha')]);
      final rig = await openRig(tester, matcher: matcher, camera: cam);
      final shot = aPhoto(rig.world, 'shot.jpg');
      rig.world.picked = aPhoto(rig.world, 'p.jpg');

      await tester.tap(base.shutter);
      await tester.pump();
      await tester.tap(base.gallery, warnIfMissed: false);
      await tester.tap(base.done, warnIfMissed: false);
      await tester.tap(base.shutter, warnIfMissed: false);
      await letRun(tester);
      expect(cam.shots, 1);
      expect(base.shutter, findsOneWidget, reason: 'Done did not leave');

      cam.shot.complete(shot.path);
      await letRun(tester);
      await base.waitCount(tester, 1);

      expect(rig.pipeline.made, 1);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('the shutter waits while the gallery picker is open', (
      tester,
    ) async {
      final picked = Completer<File?>();
      final matcher = base.ScriptedMatcher([base.sure('alpha')]);
      final rig = await openRig(tester, matcher: matcher);
      rig.picker = () => picked.future;

      await tester.tap(base.gallery);
      await tester.pump();
      await tester.tap(base.shutter, warnIfMissed: false);
      await tester.pump();
      expect(rig.camera.shots, 0);

      picked.complete(aPhoto(rig.world, 'p.jpg'));
      await letRun(tester);
      await base.waitCount(tester, 1);
      expect(rig.pipeline.made, 1);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a cancelled picker frees the screen again', (tester) async {
      final matcher = base.ScriptedMatcher([base.sure('alpha')]);
      final rig = await openRig(tester, matcher: matcher);
      rig.picker = () async => null;
      await tester.tap(base.gallery);
      await letRun(tester);
      await base.shoot(tester);
      await base.waitCount(tester, 1);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a pipeline that throws leaves the shutter working', (
      tester,
    ) async {
      final slow = SlowPipeline()..throws = StateError('boom');
      final matcher = base.ScriptedMatcher([base.sure('alpha')]);
      await openRig(tester, matcher: matcher, pipeline: slow);

      await base.shoot(tester);
      expect(tester.takeException(), isNull);
      expect(find.text(Strings.scanCutoutFailed), findsOneWidget);

      slow
        ..throws = null
        ..useGate = false
        ..result = PhotoReady(tinyPng(), cutout: true);
      await base.shoot(tester);
      expect(slow.made, 2, reason: 'the shutter took a second photo');
      await base.waitCount(tester, 1);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('closing during the shot deletes the camera file', (
      tester,
    ) async {
      final cam = SlowShotCamera();
      final rig = await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        camera: cam,
      );
      final shot = aPhoto(rig.world, 'shot.jpg');

      await tester.tap(base.shutter);
      await tester.pump();
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();
      expect(base.shutter, findsNothing);

      cam.shot.complete(shot.path);
      await tester.runAsync(() async {
        await waitFor(() => !shot.existsSync(), reason: 'the file deleted');
      });
      expect(rig.world.store.value.entries, isEmpty);
    });
  });

  group('closing while it works', () {
    testWidgets('while the matcher is pending nothing is added', (
      tester,
    ) async {
      final matcher = GatedMatcher();
      final rig = await openRig(tester, matcher: matcher);

      await base.shoot(tester);
      expect(matcher.calls, 1);
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();

      matcher.answer.complete(base.sure('alpha'));
      await letRun(tester);
      expect(tester.takeException(), isNull);
      expect(rig.world.store.value.entries, isEmpty);
      expect(
        rig.world.docs.listSync(recursive: true).whereType<File>(),
        isEmpty,
      );
    });

    testWidgets('while the cut-out runs the bake is stopped', (tester) async {
      final slow = SlowPipeline();
      final rig = await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        pipeline: slow,
      );
      await base.shoot(tester);
      expect(working, findsOneWidget);
      await tester.tap(find.byTooltip(Strings.captureClose));
      await tester.pumpAndSettle();
      slow.gate.complete(PhotoReady(tinyPng(), cutout: true));
      await letRun(tester);
      expect(tester.takeException(), isNull);
      expect(rig.world.store.value.entries, isEmpty);
    });

    testWidgets('while the "another copy?" question is open', (tester) async {
      final rig = await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        entries: {'alpha': base.owned()},
      );
      await base.shoot(tester);
      await base.pickTop(tester);
      expect(find.text(Strings.scanHaveBody), findsOneWidget);

      // The whole screen goes away under the question.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(rig.world.store.value.entryOf('alpha')!.duplicates, 0);
    });
  });

  group('the app goes to the background', () {
    testWidgets('the list of mugs survives, and the camera comes back', (
      tester,
    ) async {
      final rig = await openRig(
        tester,
        matcher: base.ScriptedMatcher([
          base.unsure(['beta', 'alpha']),
        ]),
      );
      await base.shoot(tester);
      expect(base.sheet, findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(rig.camera.isOpen, isFalse);
      expect(base.sheet, findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(rig.camera.opens, 2);
      expect(rig.camera.isOpen, isTrue);
      expect(base.sheet, findsOneWidget);

      await tester.tap(base.choice('alpha'));
      await base.waitCount(tester, 1);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a scan that runs meanwhile still ends in an add', (
      tester,
    ) async {
      final slow = SlowPipeline();
      final rig = await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        pipeline: slow,
      );
      await base.shoot(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(rig.camera.isOpen, isTrue);

      slow.gate.complete(PhotoReady(tinyPng(), cutout: true));
      await letRun(tester);
      await base.waitCount(tester, 1);
      // And the shutter takes the next one.
      slow
        ..useGate = false
        ..result = PhotoReady(tinyPng(), cutout: true);
      await tester.pump(const Duration(seconds: 5));
      await base.shoot(tester);
      expect(slow.made, 2);
    });
  });

  group('copies', () {
    testWidgets('at the copy limit it says so and asks nothing', (
      tester,
    ) async {
      final rig = await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        entries: {
          'alpha': base.owned(duplicates: CollectionEntry.maxDuplicates),
        },
      );
      await base.shoot(tester);
      await base.pickTop(tester);
      expect(find.text(Strings.scanCopyLimit('Alpha Mug')), findsOneWidget);
      expect(find.text(Strings.scanHaveBody), findsNothing);
      expect(base.chip, findsNothing);
      expect(base.count, findsNothing);
      expect(
        rig.world.store.value.entryOf('alpha')!.duplicates,
        CollectionEntry.maxDuplicates,
      );
    });

    testWidgets('the summary marks a mug that was an extra copy', (
      tester,
    ) async {
      await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha'), base.sure('gamma')]),
        entries: {'alpha': base.owned()},
      );
      await base.shoot(tester);
      await base.pickTop(tester);
      await tester.tap(find.text(Strings.scanHaveYes));
      await tester.pumpAndSettle();
      await base.waitCount(tester, 1);
      await base.shoot(tester);
      await base.waitCount(tester, 2);
      await tester.pump();

      await tester.tap(base.done);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('scan-copy-alpha')), findsOneWidget);
      expect(find.byKey(const ValueKey('scan-copy-gamma')), findsNothing);
      expect(find.text(Strings.scanSummaryCopy), findsOneWidget);
    });
  });

  group('the Undo chip waits for the list', () {
    testWidgets('its countdown is held while the list is open', (tester) async {
      await openRig(
        tester,
        matcher: base.ScriptedMatcher([
          base.sure('alpha'),
          base.unsure(['beta', 'gamma']),
        ]),
      );
      await base.shoot(tester);
      await base.waitCount(tester, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(base.chip, findsOneWidget);

      await base.shoot(tester);
      expect(base.sheet, findsOneWidget);
      // Away while the list is open, so it covers nothing; its clock is held
      // for longer than the whole countdown.
      expect(base.chip, findsNothing);
      await tester.pump(const Duration(seconds: 30));

      await tester.tap(base.none);
      await tester.pumpAndSettle();
      expect(base.chip, findsOneWidget);
      // It gets its whole time again once the list is gone.
      await tester.pump(const Duration(milliseconds: 9500));
      expect(base.chip, findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(base.chip, findsNothing);
    });
  });

  group('the fake matcher', () {
    testWidgets('says so on screen', (tester) async {
      await openRig(tester, matcher: FakeMugMatcher(() => ['alpha']));
      expect(find.byKey(const ValueKey('scan-fake-badge')), findsOneWidget);
      expect(find.text('FAKE MATCHER'), findsOneWidget);
    });

    testWidgets('a real matcher shows no badge', (tester) async {
      await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
      );
      expect(find.byKey(const ValueKey('scan-fake-badge')), findsNothing);
    });
  });

  group('the hint', () {
    testWidgets('gives way to the working card, then comes back', (
      tester,
    ) async {
      final slow = SlowPipeline();
      await openRig(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha')]),
        pipeline: slow,
      );
      expect(hint, findsOneWidget);
      await base.shoot(tester);
      expect(hint, findsNothing);
      expect(working, findsOneWidget);
      slow.gate.complete(PhotoReady(tinyPng(), cutout: true));
      await letRun(tester);
      await base.waitCount(tester, 1);
      expect(working, findsNothing);
      expect(hint, findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
