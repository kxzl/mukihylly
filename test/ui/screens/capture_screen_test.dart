import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/capture_diagnostics.dart';
import 'package:mukihylly/data/photo_picker.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/settings/printed_panel.dart';
import 'package:mukihylly/ui/screens/capture_screen.dart';
import 'package:mukihylly/ui/widgets/mug_outline.dart';

import '../../helpers/fake_camera_gateway.dart';

/// Opens the capture screen from a button, and shows what it returned.
class _Host extends StatefulWidget {
  const _Host({required this.gateway, this.diagnostics, this.pickPhoto});

  final CameraGateway gateway;
  final CaptureDiagnostics? diagnostics;
  final Future<File?> Function()? pickPhoto;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  Object? result = 'not closed';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Text('result: $result'),
          ElevatedButton(
            onPressed: () async {
              final value = await Navigator.of(context).push<String>(
                MaterialPageRoute(
                  builder: (_) => CaptureScreen(
                    openingText: Strings.captureOpening,
                    hintText: Strings.captureHint,
                    gateway: widget.gateway,
                    diagnostics: widget.diagnostics,
                    pickPhoto: widget.pickPhoto,
                    discardPhoto: widget.pickPhoto == null
                        ? null
                        : (_) async {},
                  ),
                ),
              );
              setState(() => result = value);
            },
            child: const Text('open'),
          ),
        ],
      ),
    );
  }
}

Future<void> openScreen(
  WidgetTester tester,
  CameraGateway gateway, {
  CaptureDiagnostics? diagnostics,
  Future<File?> Function()? pickPhoto,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: _Host(
        gateway: gateway,
        diagnostics: diagnostics,
        pickPhoto: pickPhoto,
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// A camera whose first opening ends when the test says so.
class _SlowOpen extends FakeCameraGateway {
  final gate = Completer<void>();

  @override
  Future<void> open() async {
    await super.open();
    if (opens == 1) await gate.future;
  }
}

/// A camera whose shot ends when the test says so.
class _SlowShot extends FakeCameraGateway {
  _SlowShot(String path) : super(photoPath: path);

  final gate = Completer<void>();

  @override
  Future<String> takePicture() async {
    await gate.future;
    return super.takePicture();
  }
}

final Finder shutter = find.byKey(const ValueKey('shutter'));
final Finder problem = find.byKey(const ValueKey('capture-problem'));
final Finder closeButton = find.byKey(const ValueKey('capture-close'));

void main() {
  testWidgets('shows the preview, the outline and the hint', (tester) async {
    final camera = FakeCameraGateway();
    await openScreen(tester, camera);

    expect(find.byKey(const ValueKey('fake-preview')), findsOneWidget);
    expect(find.byType(MugOutline), findsOneWidget);
    expect(find.text(Strings.captureHint), findsOneWidget);
    expect(shutter, findsOneWidget);
    expect(camera.isOpen, isTrue);
  });

  testWidgets('large text: Close, the hint and Take photo lie apart', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openScreen(tester, FakeCameraGateway());
    final close = tester.getRect(find.byTooltip(Strings.captureClose));
    final hint = tester.getRect(find.text(Strings.captureHint));
    final shoot = tester.getRect(shutter);
    expect(close.overlaps(hint), isFalse);
    expect(shoot.overlaps(hint), isFalse);
    expect(shoot.bottom, lessThanOrEqualTo(640));
    expect(tester.takeException(), isNull);
  });

  group('diagnostics', () {
    final panel = find.byKey(const ValueKey('diagnostics-panel'));

    testWidgets('there is no readout without diagnostics', (tester) async {
      await openScreen(tester, FakeCameraGateway());

      expect(panel, findsNothing);
    });

    testWidgets('the readout shows what the gateway reported and the '
        'lifecycle', (tester) async {
      final d = CaptureDiagnostics()..set('camera', 'id 0, back');
      await openScreen(tester, FakeCameraGateway(), diagnostics: d);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(panel, findsOneWidget);
      expect(find.textContaining('camera: id 0, back'), findsOneWidget);
      expect(find.textContaining('app paused'), findsOneWidget);
      expect(find.textContaining('app resumed'), findsOneWidget);
      // The close button and the shutter are still there to tap.
      expect(shutter, findsOneWidget);
      expect(find.byTooltip(Strings.captureClose), findsOneWidget);
    });

    testWidgets('a refused permission is in the readout', (tester) async {
      final d = CaptureDiagnostics();
      await openScreen(
        tester,
        FakeCameraGateway(
          openFailure: const CameraGatewayException(
            CameraFailure.permissionDenied,
            'CameraAccessDenied: no',
          ),
        ),
        diagnostics: d,
      );

      expect(
        find.textContaining('open failed: permissionDenied CameraAccessDenied'),
        findsOneWidget,
      );
      expect(find.text(Strings.capturePermissionDenied), findsOneWidget);
    });

    testWidgets('a failed shot is in the readout', (tester) async {
      final d = CaptureDiagnostics();
      await openScreen(
        tester,
        FakeCameraGateway(
          shotFailure: const CameraGatewayException(
            CameraFailure.error,
            'boom',
          ),
        ),
        diagnostics: d,
      );

      await tester.tap(shutter);
      await tester.pumpAndSettle();

      expect(find.textContaining('shot failed: error boom'), findsOneWidget);
    });
  });

  testWidgets('the outline sits in its own repaint boundary', (tester) async {
    await openScreen(tester, FakeCameraGateway());

    expect(
      find.descendant(
        of: find.byType(MugOutline),
        matching: find.byType(RepaintBoundary),
      ),
      findsWidgets,
    );
  });

  testWidgets('the shutter takes a picture and returns its path', (
    tester,
  ) async {
    final camera = FakeCameraGateway(photoPath: '/cache/shot-1.jpg');
    await openScreen(tester, camera);

    await tester.tap(shutter);
    await tester.pumpAndSettle();

    expect(camera.shots, 1);
    expect(find.text('result: /cache/shot-1.jpg'), findsOneWidget);
    expect(camera.isOpen, isFalse);
  });

  testWidgets('a second tap while the shot is taken does nothing', (
    tester,
  ) async {
    final camera = FakeCameraGateway();
    await openScreen(tester, camera);

    await tester.tap(shutter);
    await tester.tap(shutter, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(camera.shots, 1);
  });

  testWidgets('closing during the shot closes one page only and deletes the '
      'photo (review M6)', (tester) async {
    final dir = Directory.systemTemp.createTempSync('capture');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/shot.jpg')..writeAsBytesSync([1]);
    final camera = _SlowShot(file.path);
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        theme: AppTheme.light,
        home: const Text('home'),
      ),
    );
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('mug page')),
      ),
    );
    await tester.pumpAndSettle();
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<String>(
          builder: (_) => CaptureScreen(
            gateway: camera,
            openingText: Strings.captureOpening,
            hintText: Strings.captureHint,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(shutter);
    await tester.pump();
    await tester.tap(find.byTooltip(Strings.captureClose));
    await tester.pump(const Duration(milliseconds: 50));
    camera.gate.complete();
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );

    expect(find.text('mug page'), findsOneWidget);
    expect(file.existsSync(), isFalse);
  });

  group('problems show a message and a way out', () {
    for (final (failure, message) in [
      (CameraFailure.permissionDenied, Strings.capturePermissionDenied),
      (CameraFailure.noCamera, Strings.captureNoCamera),
      (CameraFailure.error, Strings.captureError),
    ]) {
      testWidgets('on open: $failure', (tester) async {
        final camera = FakeCameraGateway(
          openFailure: CameraGatewayException(failure),
        );
        await openScreen(tester, camera);

        expect(find.text(message), findsOneWidget);
        expect(shutter, findsNothing);

        await tester.tap(closeButton);
        await tester.pumpAndSettle();

        expect(find.text('result: null'), findsOneWidget);
        expect(camera.isOpen, isFalse);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('an unexpected exception on open is a camera error', (
      tester,
    ) async {
      await openScreen(tester, _ThrowingGateway());

      expect(find.text(Strings.captureError), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed shot shows the camera error', (tester) async {
      final camera = FakeCameraGateway(
        shotFailure: const CameraGatewayException(CameraFailure.error),
      );
      await openScreen(tester, camera);

      await tester.tap(shutter);
      await tester.pumpAndSettle();

      expect(find.text(Strings.captureError), findsOneWidget);
      expect(closeButton, findsOneWidget);
    });
  });

  testWidgets('the camera is disposed when the screen is closed', (
    tester,
  ) async {
    final camera = FakeCameraGateway();
    await openScreen(tester, camera);
    expect(camera.isOpen, isTrue);

    await tester.tap(find.byTooltip(Strings.captureClose));
    await tester.pumpAndSettle();

    expect(camera.isOpen, isFalse);
    expect(camera.disposes, 1);
    expect(find.text('result: null'), findsOneWidget);
  });

  testWidgets('the camera is released on pause and reopened on resume', (
    tester,
  ) async {
    final camera = FakeCameraGateway();
    await openScreen(tester, camera);
    expect(camera.opens, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(camera.isOpen, isFalse);
    expect(camera.disposes, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.opens, 2);
    expect(camera.isOpen, isTrue);
    expect(shutter, findsOneWidget);
  });

  testWidgets('a permission refusal is retried when the app comes back', (
    tester,
  ) async {
    final camera = FakeCameraGateway(
      openFailure: const CameraGatewayException(CameraFailure.permissionDenied),
    );
    await openScreen(tester, camera);
    expect(problem, findsOneWidget);

    camera.openFailure = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(problem, findsNothing);
    expect(shutter, findsOneWidget);
  });

  testWidgets('saying no in the permission dialog does not ask again at once '
      '(review M7)', (tester) async {
    final camera = FakeCameraGateway(
      openFailure: const CameraGatewayException(CameraFailure.permissionDenied),
    );
    await openScreen(tester, camera);
    // The dialog only takes the focus: inactive, never paused.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.opens, 1);
    expect(problem, findsOneWidget);
  });

  testWidgets('the gallery after a refusal does not ask for the camera again', (
    tester,
  ) async {
    final camera = FakeCameraGateway(
      openFailure: const CameraGatewayException(CameraFailure.permissionDenied),
    );
    final picked = Completer<File?>();
    await openScreen(tester, camera, pickPhoto: () => picked.future);
    await tester.tap(find.byKey(const ValueKey('capture-gallery')));
    await tester.pump();
    // The gallery covers the app, and is closed again.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    picked.complete(null);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.opens, 1);
    expect(problem, findsOneWidget);

    // A visit to the phone's settings still counts.
    camera.openFailure = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.opens, 2);
    expect(shutter, findsOneWidget);
  });

  for (final failure in [null, CameraFailure.permissionDenied]) {
    testWidgets('says that the photo is fetched, and that it did not come, '
        'camera ${failure?.name ?? 'on'}', (tester) async {
      addTearDown(() => fetchingPhoto.value = false);
      final picked = Completer<File?>();
      await openScreen(
        tester,
        FakeCameraGateway(
          openFailure: failure == null ? null : CameraGatewayException(failure),
        ),
        pickPhoto: () => picked.future,
      );
      await tester.tap(find.byKey(const ValueKey('capture-gallery')));
      await tester.pump();
      expect(find.text(Strings.fetchingPhoto), findsNothing);
      fetchingPhoto.value = true;
      await tester.pumpAndSettle();
      expect(find.text(Strings.fetchingPhoto), findsOneWidget);

      fetchingPhoto.value = false;
      picked.completeError(const PhotoFetchFailed());
      await tester.pumpAndSettle();
      expect(find.text(Strings.fetchingPhoto), findsNothing);
      expect(find.text(Strings.photoStalled), findsOneWidget);
    });
  }

  testWidgets('saying no after the screen went off does not ask again', (
    tester,
  ) async {
    final camera = _SlowOpen();
    await openScreen(tester, camera);
    // The screen goes off over the permission dialog; the answer comes before
    // the app is back in front.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    camera.gate.completeError(
      const CameraGatewayException(CameraFailure.permissionDenied),
    );
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.opens, 1);
    expect(problem, findsOneWidget);
  });

  testWidgets('saying yes after the screen went off opens the camera', (
    tester,
  ) async {
    final camera = _SlowOpen();
    await openScreen(tester, camera);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    camera.gate.completeError(
      const CameraGatewayException(CameraFailure.error, 'open overtaken'),
    );
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.opens, 2);
    expect(shutter, findsOneWidget);
  });

  testWidgets('locks to portrait while open and lets go on close', (
    tester,
  ) async {
    final calls = <List<dynamic>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          calls.add(call.arguments as List<dynamic>);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await openScreen(tester, FakeCameraGateway());
    expect(calls.last, ['DeviceOrientation.portraitUp']);

    await tester.tap(find.byTooltip(Strings.captureClose));
    await tester.pumpAndSettle();
    expect(calls.last, isEmpty);
  });

  testWidgets('the chrome is kit pieces: Close with its word, paper hint', (
    tester,
  ) async {
    await openScreen(tester, FakeCameraGateway());
    expect(find.text(Strings.captureClose), findsOneWidget);
    expect(find.text(Strings.captureShutter), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text(Strings.captureHint),
        matching: find.byType(PrintedPanel),
      ),
      findsOneWidget,
    );
    // The shutter is still the one round camera button.
    expect(shutter, findsOneWidget);
  });

  testWidgets(
    'a problem is words on flat paper with a kit button, at big text',
    (tester) async {
      tester.view.physicalSize = const Size(411 * 2, 600 * 2);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openScreen(
        tester,
        FakeCameraGateway(
          openFailure: const CameraGatewayException(
            CameraFailure.permissionDenied,
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.ancestor(of: problem, matching: find.byType(PrintedPanel)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: closeButton, matching: find.byType(PencilButton)),
        findsNothing,
        reason: 'the key is on the button itself',
      );
      expect(tester.widget(closeButton), isA<PencilButton>());
    },
  );

  testWidgets('the opening text says why the camera is needed', (tester) async {
    final camera = _SlowGateway();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: CaptureScreen(
          gateway: camera,
          openingText: Strings.captureOpening,
          hintText: Strings.captureHint,
        ),
      ),
    );
    await tester.pump();

    expect(find.text(Strings.captureOpening), findsOneWidget);
    expect(find.byTooltip(Strings.captureClose), findsOneWidget);

    camera.finish();
    await tester.pumpAndSettle();
    expect(shutter, findsOneWidget);
  });

  _ownWordsTests();
}

/// The screen of a page that sends the photo, with its own words.
Widget _sendPage(CameraGateway camera) => MaterialApp(
  theme: AppTheme.light,
  home: CaptureScreen(
    gateway: camera,
    openingText: 'Starting the camera.',
    hintText: 'Fill the outline.',
    zoomChoice: true,
  ),
);

final Finder _once = find.byKey(const ValueKey('capture-zoom-0'));
final Finder _twice = find.byKey(const ValueKey('capture-zoom-1'));

void _ownWordsTests() {
  testWidgets('a page with its own words never says that the photo stays on '
      'the phone', (tester) async {
    const promise = 'stays on your phone';
    expect(Strings.captureOpening, contains(promise));
    final stays = find.textContaining(promise);
    final camera = _SlowGateway();
    await tester.pumpWidget(_sendPage(camera));
    await tester.pump();
    expect(find.text('Starting the camera.'), findsOneWidget);
    expect(stays, findsNothing);

    camera.finish();
    await tester.pumpAndSettle();
    expect(find.text('Fill the outline.'), findsOneWidget);
    expect(find.text(Strings.captureHint), findsNothing);
    expect(stays, findsNothing);
  });

  testWidgets('1x and 2x zoom the camera, and the one in use is chosen', (
    tester,
  ) async {
    final camera = FakeCameraGateway(maxZoom: 8)..zoom = 2;
    await tester.pumpWidget(_sendPage(camera));
    await tester.pumpAndSettle();
    bool chosen(Finder f) => tester
        .widget<PencilChip>(
          find.descendant(of: f, matching: find.byType(PencilChip)),
        )
        .selected;
    expect(find.text('1x'), findsOneWidget);
    expect(find.text('2x'), findsOneWidget);
    expect((chosen(_once), chosen(_twice)), (false, true));

    await tester.tap(_once);
    await tester.pumpAndSettle();
    expect((chosen(_once), chosen(_twice)), (true, false));
    await tester.tap(_twice);
    await tester.pumpAndSettle();
    expect(camera.zooms, [1, 2]);
    expect((chosen(_once), chosen(_twice)), (false, true));
  });

  testWidgets('a screen reader hears the word zoom, and which is in use', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_sendPage(FakeCameraGateway(maxZoom: 8)..zoom = 2));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(_twice),
      matchesSemantics(
        label: 'Zoom 2x',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('a camera that stops short of 2x offers what it has', (
    tester,
  ) async {
    await tester.pumpWidget(_sendPage(FakeCameraGateway(maxZoom: 1.5)));
    await tester.pumpAndSettle();
    expect(find.text('1.5x'), findsOneWidget);
  });

  testWidgets('no zoom buttons on a camera that cannot zoom', (tester) async {
    await tester.pumpWidget(_sendPage(FakeCameraGateway()));
    await tester.pumpAndSettle();
    expect(find.byType(PencilChip), findsNothing);
    expect(shutter, findsOneWidget);
  });

  testWidgets('My photo has no zoom buttons', (tester) async {
    await openScreen(tester, FakeCameraGateway(maxZoom: 8));
    expect(find.byType(PencilChip), findsNothing);
  });

  testWidgets('large text: the zoom buttons lie clear of the rest', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_sendPage(FakeCameraGateway(maxZoom: 8)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final zoom = tester.getRect(_twice);
    expect(zoom.overlaps(tester.getRect(shutter)), isFalse);
    expect(
      zoom.overlaps(tester.getRect(find.text('Fill the outline.'))),
      isFalse,
    );
    expect(tester.getRect(shutter).bottom, lessThanOrEqualTo(640));
  });
}

class _ThrowingGateway extends FakeCameraGateway {
  @override
  Future<void> open() async => throw StateError('plugin broke');
}

/// Opens only after [finish] is called.
class _SlowGateway extends FakeCameraGateway {
  final Completer<void> _done = Completer<void>();

  void finish() => _done.complete();

  @override
  Future<void> open() async {
    await _done.future;
    isOpen = true;
  }
}
