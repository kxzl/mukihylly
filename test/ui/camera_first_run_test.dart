import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/frame_analyzer.dart';
import 'package:mukihylly/data/mlkit_subject_segmenter.dart';
import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/theme/app_theme.dart';

import '../helpers/fake_camera_gateway.dart';
import '../helpers/fake_pipeline.dart';
import '../helpers/fake_segmenter.dart';
import 'screens/my_photo_screen_test.dart' as photo;
import 'screens/scan_live_test.dart' as live;
import 'screens/scan_screen_test.dart' as scan;

/// A segmenter that says where its model is.
class _Checkable extends FakeSegmenter implements CheckableSegmenter {
  _Checkable(this.state);

  SegmenterState state;
  int checks = 0;

  @override
  Future<SegmenterState> check() async {
    checks++;
    return state;
  }
}

/// Its first check never ends by itself (or throws); later ones say ready.
class _Stuck extends FakeSegmenter implements CheckableSegmenter {
  _Stuck({this.throws = false});

  final bool throws;
  final first = Completer<SegmenterState>();
  int checks = 0;

  @override
  Future<SegmenterState> check() {
    if (++checks > 1) return Future.value(SegmenterState.ready);
    if (throws) return Future.error(StateError('check'));
    return first.future;
  }
}

final Finder find_ = find.byKey(const ValueKey('scan-find'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => L10n.setLanguage('en'));

  for (final language in L10n.supported) {
    testWidgets('the model still downloading ($language): getting ready, find '
        'by name, and on by itself when it is there', (tester) async {
      final segmenter = _Checkable(SegmenterState.downloading);
      await live.openLive(
        tester,
        [live.always(const FrameUnavailable(FrameTimings()))],
        language: language,
        segmenter: segmenter,
      );
      expect(find.text(Strings.scanGettingReady), findsOneWidget);
      expect(find.text(Strings.scanHintFill), findsNothing);
      expect(find_, findsOneWidget);
      // A picture now would be thrown away: no shutter, and Find leads.
      expect(find.byKey(const ValueKey('shutter')), findsNothing);
      expect(tester.widget<PencilButton>(find_).primary, isTrue);
      expect(tester.takeException(), isNull);
      // Still coming: asked again, the text stays.
      await tester.pump(const Duration(seconds: 4));
      expect(find.text(Strings.scanGettingReady), findsOneWidget);
      segmenter.state = SegmenterState.ready;
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanGettingReady), findsNothing);
      expect(find.text(Strings.scanHint), findsOneWidget);
      expect(find_, findsNothing);
      expect(find.byKey(const ValueKey('shutter')), findsOneWidget);
    });
  }

  for (final throws in [false, true]) {
    final how = throws ? 'throws' : 'never ends';
    testWidgets('a first check that $how: the camera goes on by itself', (
      tester,
    ) async {
      final segmenter = _Stuck(throws: throws);
      await live.openLive(tester, [
        live.always(const FrameEmpty(FrameTimings(), 'none')),
      ], segmenter: segmenter);
      if (!throws) {
        await tester.pump(moduleCheckLimit - const Duration(seconds: 1));
        expect(segmenter.checks, 1);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text(Strings.scanGettingReady), findsOneWidget);
      }
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(segmenter.checks, 2);
      expect(find.text(Strings.scanGettingReady), findsNothing);
      expect(find.text(Strings.scanHint), findsOneWidget);
      expect(find.byKey(const ValueKey('shutter')), findsOneWidget);
      // The late answer to the check that was given up changes nothing.
      if (!throws) segmenter.first.complete(SegmenterState.unavailable);
      await tester.pumpAndSettle();
      expect(find.text(Strings.scanHint), findsOneWidget);
      expect(find_, findsNothing);
    });
  }

  /// Two minutes of checks, one at a time.
  Future<void> waitLong(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(seconds: 3));
    }
    await tester.pump();
  }

  testWidgets('a slow download: after half a minute the camera goes on '
      'without, and changes over by itself when it is there', (tester) async {
    final segmenter = _Checkable(SegmenterState.downloading);
    final rig = await live.openLive(tester, [
      live.always(const FrameUnavailable(FrameTimings())),
    ], segmenter: segmenter);
    await tester.pump(const Duration(seconds: 25));
    expect(find.text(Strings.scanGettingReady), findsOneWidget);
    expect(rig.camera.streaming, isFalse);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanGettingReady), findsNothing);
    expect(find.text(Strings.scanHintFill), findsOneWidget);
    expect(find_, findsOneWidget);
    expect(find.byKey(const ValueKey('shutter')), findsOneWidget);
    expect(rig.camera.streaming, isTrue);
    segmenter.state = SegmenterState.ready;
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanHintFill), findsNothing);
    expect(find.text(Strings.scanHint), findsOneWidget);
    expect(find_, findsNothing);
    expect(rig.camera.streaming, isTrue);
  });

  Future<void> leaveAndReturn(WidgetTester tester, _Checkable segmenter) async {
    void to(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);
    to(AppLifecycleState.inactive);
    to(AppLifecycleState.hidden);
    to(AppLifecycleState.paused);
    final checks = segmenter.checks;
    await tester.pump(const Duration(seconds: 30));
    expect(segmenter.checks, checks, reason: 'asked in the background');
    to(AppLifecycleState.hidden);
    to(AppLifecycleState.inactive);
    to(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 4));
    expect(segmenter.checks, greaterThan(checks + 1));
  }

  testWidgets('no checks in the background, and again on return', (
    tester,
  ) async {
    final segmenter = _Checkable(SegmenterState.downloading);
    await live.openLive(tester, [
      live.always(const FrameUnavailable(FrameTimings())),
    ], segmenter: segmenter);
    await leaveAndReturn(tester, segmenter);
  });

  testWidgets('a gallery photo tried while getting ready says it is kept', (
    tester,
  ) async {
    final rig = await live.openLive(
      tester,
      [live.always(const FrameUnavailable(FrameTimings()))],
      segmenter: _Checkable(SegmenterState.downloading),
      pickPhoto: () async => File('picked.jpg'),
    );
    rig.pipeline.result = const PhotoUnavailable(downloading: true);
    await tester.tap(scan.gallery);
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanPhotoWaits), findsOneWidget);
    await tester.pump(const Duration(seconds: 25));
    expect(find.text(Strings.scanPhotoWaits), findsOneWidget);
    expect(rig.matcher.calls, 0);
    // Not for ever: then it is looked at without the cut-out.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanPhotoWaits), findsNothing);
    expect(rig.pipeline.squares, [false]);
    expect(find.byKey(const ValueKey('scan-sheet')), findsOneWidget);
  });

  testWidgets('a look that finds the model missing says getting ready', (
    tester,
  ) async {
    final rig = await live.openLive(tester, [
      live.always(const FrameUnavailable(FrameTimings(), downloading: true)),
    ]);
    await rig.feed(tester, 1000);
    expect(find.text(Strings.scanGettingReady), findsOneWidget);
    expect(rig.camera.streaming, isFalse);
  });

  group('my photo while the model downloads', () {
    Future<photo.World> open(
      WidgetTester tester,
      FakeSegmenter segmenter,
    ) async {
      final pipeline = FakePipeline(
        result: const PhotoUnavailable(downloading: true),
        segmenter: segmenter,
      );
      final w = photo.World(pipeline: pipeline);
      await photo.pumpDetail(tester, 'alpha', world: w);
      await photo.takePhoto(tester);
      expect(find.text(Strings.photoGettingReady), findsOneWidget);
      expect(find.text(Strings.photoNoCutout), findsNothing);
      expect(photo.asIs, findsOneWidget);
      return w;
    }

    testWidgets('it makes the picture by itself once it is there', (
      tester,
    ) async {
      final segmenter = _Checkable(SegmenterState.downloading);
      final w = await open(tester, segmenter);
      final pipeline = w.pipeline as FakePipeline;
      await tester.pump(const Duration(seconds: 4));
      expect(pipeline.made, 1);
      segmenter.state = SegmenterState.ready;
      pipeline.result = PhotoReady(tinyPng());
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(pipeline.made, 2);
      expect(photo.keep, findsOneWidget);
    });

    for (final throws in [false, true]) {
      final how = throws ? 'throws' : 'never ends';
      testWidgets('a first check that $how: it goes on by itself', (
        tester,
      ) async {
        final segmenter = _Stuck(throws: throws);
        final w = await open(tester, segmenter);
        final pipeline = w.pipeline as FakePipeline;
        pipeline.result = PhotoReady(tinyPng());
        // The first check is made, then given up, then the next one.
        await tester.pump(const Duration(seconds: 4));
        if (!throws) {
          await tester.pump(moduleCheckLimit - const Duration(seconds: 2));
          expect(segmenter.checks, 1);
        }
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        expect(segmenter.checks, 2);
        expect(pipeline.made, 2);
        expect(photo.keep, findsOneWidget);
        if (!throws) segmenter.first.complete(SegmenterState.unavailable);
        await tester.pumpAndSettle();
        expect(photo.keep, findsOneWidget);
        expect(find.text(Strings.photoNoCutout), findsNothing);
      });
    }

    testWidgets('after two minutes it says still not ready, and goes on', (
      tester,
    ) async {
      final segmenter = _Checkable(SegmenterState.downloading);
      final w = await open(tester, segmenter);
      final pipeline = w.pipeline as FakePipeline;
      await waitLong(tester);
      expect(find.text(Strings.photoStillNotReady), findsOneWidget);
      expect(photo.asIs, findsOneWidget);
      segmenter.state = SegmenterState.ready;
      pipeline.result = PhotoReady(tinyPng());
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(photo.keep, findsOneWidget);
    });

    testWidgets('no checks in the background, and again on return', (
      tester,
    ) async {
      final segmenter = _Checkable(SegmenterState.downloading);
      await open(tester, segmenter);
      await leaveAndReturn(tester, segmenter);
    });

    testWidgets('the photo as it is stops the waiting', (tester) async {
      final segmenter = _Checkable(SegmenterState.downloading);
      final w = await open(tester, segmenter);
      await tester.tap(photo.asIs);
      await tester.pumpAndSettle();
      segmenter.state = SegmenterState.ready;
      await tester.pump(const Duration(seconds: 8));
      expect((w.pipeline as FakePipeline).made, 1);
      expect(photo.keep, findsOneWidget);
    });
  });

  group('ML Kit', () {
    PlatformException said(String message) => PlatformException(
      code: 'Subject segmentation failure!',
      message: message,
    );

    test('its waiting words mean downloading, else not available', () {
      expect(
        mapSegmenterError(
          said(
            'Waiting for the subject segmentation optional module to be '
            'downloaded. Please wait.',
          ),
        ),
        isA<SegmenterDownloading>(),
      );
      final other = mapSegmenterError(said('Google Play services missing'));
      expect(other, isA<SegmenterUnavailable>());
      expect(other, isNot(isA<SegmenterDownloading>()));
    });

    for (final (play, matcher) in [
      (true, isA<SegmenterDownloading>()),
      (false, isNot(isA<SegmenterDownloading>())),
    ]) {
      test('waiting words on a phone with Google Play $play', () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(MlKitSubjectSegmenter.channel, (
          call,
        ) async {
          if (call.method == 'playServices') return play;
          throw said('Waiting for the optional module to be downloaded.');
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(
            MlKitSubjectSegmenter.channel,
            null,
          ),
        );
        await expectLater(
          MlKitSubjectSegmenter(isAndroid: true).cutPixels(live.cutout),
          throwsA(allOf(isA<SegmenterUnavailable>(), matcher)),
        );
      });
    }
  });

  group('the status bar on a camera page', () {
    for (final (brightness, after) in [
      (Brightness.light, AppBars.afterCamera),
      (Brightness.dark, AppBars.evening),
    ]) {
      testWidgets('light icons, and back afterwards (${brightness.name})', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await scan.pumpScan(
          tester,
          matcher: scan.ScriptedMatcher([scan.sure('alpha')]),
        );
        expect(SystemChrome.latestStyle, AppBars.camera);
        expect(
          SystemChrome.latestStyle!.statusBarIconBrightness,
          Brightness.light,
        );
        await tester.tap(find.text(Strings.captureClose));
        await tester.pumpAndSettle();
        expect(SystemChrome.latestStyle, after);
      });
    }

    testWidgets('the same on the my photo camera', (tester) async {
      await photo.pumpDetail(tester, 'alpha');
      await tester.tap(photo.add);
      await tester.pumpAndSettle();
      expect(SystemChrome.latestStyle, AppBars.camera);
      await tester.tap(find.text(Strings.captureClose));
      await tester.pumpAndSettle();
      expect(SystemChrome.latestStyle, AppBars.afterCamera);
    });
  });

  testWidgets('a refused camera says nothing about getting ready', (
    tester,
  ) async {
    await live.openLive(
      tester,
      [live.always(const FrameUnavailable(FrameTimings()))],
      segmenter: _Checkable(SegmenterState.downloading),
      camera: FakeCameraGateway(
        openFailure: const CameraGatewayException(
          CameraFailure.permissionDenied,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanGettingReady), findsNothing);
    expect(find.text(Strings.captureClose), findsOneWidget);
  });

  testWidgets('a refused camera has one Close and no Done', (tester) async {
    await live.openLive(
      tester,
      [live.always(const FrameUnavailable(FrameTimings()))],
      camera: FakeCameraGateway(
        openFailure: const CameraGatewayException(
          CameraFailure.permissionDenied,
        ),
      ),
    );
    expect(find.text(Strings.captureClose), findsOneWidget);
    expect(find.text(Strings.scanDone).hitTestable(), findsNothing);
    expect(find.text(Strings.scanChoosePhoto), findsOneWidget);
    await tester.tap(find.text(Strings.captureClose));
    await tester.pumpAndSettle();
    expect(find.text(Strings.scanChoosePhoto), findsNothing);
  });
}
