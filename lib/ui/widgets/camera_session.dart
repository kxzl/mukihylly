// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/camera_gateway.dart';
import '../../data/capture_diagnostics.dart';

/// Where a camera screen is in the life of its camera.
enum CameraPhase { opening, ready, taking, failed }

/// The life of one camera on a screen: opens it after the first frame, frees
/// it when the screen closes or the app goes to the background, opens it again
/// when the app comes back, and locks the screen to portrait meanwhile. The
/// guided capture screen and the scan screen share it.
///
/// The screen adds `with WidgetsBindingObserver, CameraSession<...>`, calls
/// [initCamera] in `initState` and [disposeCamera] in `dispose`, and reads
/// [phase] and [failure] in `build`.
mixin CameraSession<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  /// The camera. The screen opens it and disposes it.
  CameraGateway get gateway;

  /// The readout of a phone test build, or null.
  CaptureDiagnostics? get diagnostics;

  CameraPhase phase = CameraPhase.opening;
  CameraFailure failure = CameraFailure.error;

  /// Counts opens and releases, so an open that finishes after the camera was
  /// released again (a quick pause) cleans up after itself.
  int _session = 0;

  /// True while the camera is released because the app is in the background.
  bool _released = false;

  /// True when the app was in the background since the last [_open]. The
  /// phone's permission dialog does not put it there, a visit to the phone's
  /// settings does.
  bool _wasAway = false;

  /// True while the gallery the screen opened covers the app. That is no visit
  /// to the phone's settings either.
  bool get galleryOpen => false;

  /// Called after [phase] changed (opening, ready, taking, failed). A screen
  /// that reads the camera's live stream starts and stops it here.
  void cameraPhaseChanged() {}

  /// Call from `initState`.
  void initCamera() {
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    // After the first frame, so the reason text is on screen before the phone
    // shows the permission dialog.
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  /// Call from `dispose`, before `super.dispose()`.
  void disposeCamera() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(const []);
    _session++;
    gateway.dispose();
  }

  /// The screen was folded, unfolded, split or turned.
  @override
  void didChangeMetrics() => gateway.screenTurned();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    diagnostics?.event('app ${state.name}');
    if (state == AppLifecycleState.paused) {
      _release();
    } else if (state == AppLifecycleState.resumed &&
        (_released || (phase == CameraPhase.failed && _wasAway))) {
      // Only a failure from before a real pause is tried again: right after
      // the permission dialog the app also resumes, and asking again at once
      // would use up the last time Android lets the app ask.
      _released = false;
      _open();
    }
  }

  Future<void> _open() async {
    if (!mounted) return;
    _wasAway = false;
    final session = ++_session;
    setState(() => phase = CameraPhase.opening);
    cameraPhaseChanged();
    try {
      await gateway.open();
    } on CameraGatewayException catch (e) {
      diagnostics?.event('open failed: ${e.failure.name} ${e.detail}');
      if (!mounted) return;
      if (session == _session) {
        _fail(e.failure);
      } else if (_released && e.failure == CameraFailure.permissionDenied) {
        // The screen went off while the phone asked, and the answer, which
        // comes before the app is back, was no: do not ask again.
        _released = false;
        _wasAway = false;
        _fail(e.failure);
      }
      return;
    } catch (e) {
      diagnostics?.event('open failed: $e');
      if (session == _session && mounted) _fail(CameraFailure.error);
      return;
    }
    // Released or closed while opening: the gateway has freed its own camera
    // (a late dispose here could free a newer one).
    if (session != _session || !mounted) return;
    setState(() => phase = CameraPhase.ready);
    cameraPhaseChanged();
  }

  void _fail(CameraFailure why) {
    setState(() {
      failure = why;
      phase = CameraPhase.failed;
    });
    cameraPhaseChanged();
  }

  /// Frees the camera while the app is in the background. The next resume
  /// opens it again.
  void _release() {
    final refused =
        phase == CameraPhase.failed &&
        failure == CameraFailure.permissionDenied;
    if (!(refused && galleryOpen)) _wasAway = true;
    if (phase == CameraPhase.failed) return;
    _released = true;
    _session++;
    gateway.dispose();
    if (mounted) setState(() => phase = CameraPhase.opening);
    cameraPhaseChanged();
  }

  /// Takes a picture and returns the path of the JPEG file (the caller owns
  /// it), or null when the camera is not ready or the shot failed (the screen
  /// then shows the problem). The phase stays [CameraPhase.taking] until
  /// [shotHandled].
  Future<String?> takePhoto() async {
    if (phase != CameraPhase.ready) return null;
    final session = _session;
    setState(() => phase = CameraPhase.taking);
    cameraPhaseChanged();
    try {
      return await gateway.takePicture();
    } on CameraGatewayException catch (e) {
      diagnostics?.event('shot failed: ${e.failure.name} ${e.detail}');
      if (session == _session && mounted) _fail(e.failure);
    } catch (e) {
      diagnostics?.event('shot failed: $e');
      if (session == _session && mounted) _fail(CameraFailure.error);
    }
    return null;
  }

  /// The screen is done with the shot it took: ready for the next one.
  void shotHandled() {
    if (mounted && phase == CameraPhase.taking) {
      setState(() => phase = CameraPhase.ready);
      cameraPhaseChanged();
    }
  }
}
