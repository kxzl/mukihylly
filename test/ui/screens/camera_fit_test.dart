import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/data/photo_store.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/subject_segmenter.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/ui/capture_scope.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/scan_screen.dart';
import 'package:mukihylly/ui/screens/scanner_page.dart';
import 'package:mukihylly/ui/widgets/camera_parts.dart';

import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_camera_gateway.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_pipeline.dart';
import '../../helpers/fake_segmenter.dart';
import '../../helpers/fixture_catalog.dart';
import 'scan_screen_test.dart' show ScriptedMatcher, sure;

/// Every state of the camera page on a 320x640 phone with its font at 2.0:
/// each button is whole on the screen, and a touch anywhere in it reaches it.

/// A segmenter Google Play is still fetching.
class _Fetching extends FakeSegmenter implements CheckableSegmenter {
  _Fetching([this.state = SegmenterState.downloading]);

  final SegmenterState state;

  @override
  Future<SegmenterState> check() async => state;
}

enum _State { gettingReady, noCutout, noPermission, noCamera, failed, offer }

const Map<_State, List<String>> _buttons = {
  _State.gettingReady: ['scan-find', 'scan-gallery', 'scan-done'],
  _State.noCutout: ['scan-find', 'shutter', 'scan-gallery', 'scan-done'],
  _State.noPermission: ['camera-settings', 'scan-find', 'scan-gallery'],
  _State.noCamera: ['scan-find', 'scan-gallery'],
  _State.failed: ['scan-find', 'scan-gallery'],
  _State.offer: ['scanner-get', 'scanner-find'],
};

/// Fails unless the whole of [button] is on the screen and nothing lies over
/// or cuts off any part of it.
void _expectWhole(WidgetTester tester, Finder button, String what) {
  expect(button, findsOneWidget, reason: what);
  final box = tester.renderObject<RenderBox>(button);
  final rect = tester.getRect(button);
  final screen = Offset.zero & tester.view.physicalSize / 2;
  expect(
    screen.expandToInclude(rect),
    screen,
    reason: '$what is off the screen: $rect',
  );
  final inner = rect.deflate(3);
  for (final point in [
    inner.center,
    inner.topLeft,
    inner.topRight,
    inner.bottomLeft,
    inner.bottomRight,
    inner.topCenter,
    inner.bottomCenter,
  ]) {
    final hit = tester.hitTestOnBinding(point);
    expect(
      hit.path.any((e) => e.target == box),
      isTrue,
      reason: '$what is covered or cut off at $point of $rect',
    );
  }
}

Future<void> _open(
  WidgetTester tester,
  _State state,
  String language,
  ClearSetting look,
) async {
  tester.view
    ..physicalSize = const Size(640, 1280)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(() => L10n.setLanguage('en'));
  final failure = switch (state) {
    _State.noPermission => CameraFailure.permissionDenied,
    _State.noCamera => CameraFailure.noCamera,
    _State.failed => CameraFailure.error,
    _ => null,
  };
  await tester.pumpWidget(
    MukihyllyApp(
      repository: fakeRepository(catalog: fixtureCatalog()),
      collection: fakeCollection(
        settings: AppSettings(language: language, clear: look),
      ),
      capture: CaptureServices(
        photos: PhotoStore(Directory.systemTemp),
        pipeline: FakePipeline(
          segmenter: switch (state) {
            _State.gettingReady => _Fetching(),
            _State.noCutout => _Fetching(SegmenterState.unavailable),
            _ => null,
          },
        ),
        camera: () => FakeCameraGateway(
          openFailure: failure == null ? null : CameraGatewayException(failure),
        ),
      ),
      matcher: ScriptedMatcher([sure('alpha')]),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  Navigator.of(context).push(
    state == _State.offer
        ? MaterialPageRoute<void>(builder: (_) => const ScannerPage())
        : ScanScreen.route(context)!,
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUpAll(loadBundledFonts);

  for (final state in _State.values) {
    for (final look in [ClearSetting.normal, ClearSetting.clear]) {
      for (final language in ['en', 'nb', 'fi', 'sv']) {
        testWidgets('${state.name}, ${look.name}, $language: every button is '
            'whole', (tester) async {
          await _open(tester, state, language, look);
          expect(tester.takeException(), isNull);
          for (final key in _buttons[state]!) {
            // The offer keys its buttons with their padding.
            var button = find.byKey(ValueKey(key));
            if (state == _State.offer) {
              button = find.descendant(
                of: button,
                matching: find.byType(PencilButton),
              );
            }
            // The offer is one long page: its buttons are scrolled to.
            if (state == _State.offer) {
              await tester.ensureVisible(button);
              await tester.pump();
            }
            _expectWhole(tester, button, key);
          }
          if (state != _State.offer) {
            _expectWhole(tester, find.byType(CameraCloseButton), 'close');
          }
          // Past the module check's timer.
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
