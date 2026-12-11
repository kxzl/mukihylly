// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/camera_gateway.dart';
import '../../data/capture_diagnostics.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../widgets/diagnostics_panel.dart';
import '../widgets/mug_outline.dart';

/// Guided capture: a full-screen camera preview with the mug outline in the
/// middle and a round shutter. Closing returns null; a photo returns the path
/// of the JPEG file (`Navigator.pop`). The caller owns that file.
///
/// Nothing here runs before the screen is opened. The camera is released when
/// the screen closes and when the app goes to the background, and opened again
/// when the app comes back. The screen locks to portrait while it is open.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, required this.gateway, this.diagnostics});

  /// The camera. The screen opens it and disposes it.
  final CameraGateway gateway;

  /// The readout of a phone test build, or null.
  final CaptureDiagnostics? diagnostics;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

enum _Phase { opening, ready, taking, failed }

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  _Phase _phase = _Phase.opening;
  CameraFailure _failure = CameraFailure.error;

  /// Counts opens and releases, so an open that finishes after the camera was
  /// released again (a quick pause) cleans up after itself.
  int _session = 0;

  /// True while the camera is released because the app is in the background.
  bool _released = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    // After the first frame, so the reason text is on screen before the phone
    // shows the permission dialog.
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(const []);
    _session++;
    widget.gateway.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.diagnostics?.event('app ${state.name}');
    if (state == AppLifecycleState.paused) {
      _release();
    } else if (state == AppLifecycleState.resumed &&
        (_released || _phase == _Phase.failed)) {
      _released = false;
      _open();
    }
  }

  Future<void> _open() async {
    if (!mounted) return;
    final session = ++_session;
    setState(() => _phase = _Phase.opening);
    try {
      await widget.gateway.open();
    } on CameraGatewayException catch (e) {
      widget.diagnostics?.event('open failed: ${e.failure.name} ${e.detail}');
      if (session == _session && mounted) _fail(e.failure);
      return;
    } catch (e) {
      widget.diagnostics?.event('open failed: $e');
      if (session == _session && mounted) _fail(CameraFailure.error);
      return;
    }
    // Released or closed while opening: the gateway has freed its own camera
    // (a late dispose here could free a newer one).
    if (session != _session || !mounted) return;
    setState(() => _phase = _Phase.ready);
  }

  void _fail(CameraFailure failure) {
    setState(() {
      _failure = failure;
      _phase = _Phase.failed;
    });
  }

  /// Frees the camera while the app is in the background. The next resume
  /// opens it again.
  void _release() {
    if (_phase == _Phase.failed) return;
    _released = true;
    _session++;
    widget.gateway.dispose();
    if (mounted) setState(() => _phase = _Phase.opening);
  }

  Future<void> _shoot() async {
    if (_phase != _Phase.ready) return;
    final session = _session;
    setState(() => _phase = _Phase.taking);
    try {
      final path = await widget.gateway.takePicture();
      if (mounted) Navigator.of(context).pop(path);
    } on CameraGatewayException catch (e) {
      widget.diagnostics?.event('shot failed: ${e.failure.name} ${e.detail}');
      if (session == _session && mounted) _fail(e.failure);
    } catch (e) {
      widget.diagnostics?.event('shot failed: $e');
      if (session == _session && mounted) _fail(CameraFailure.error);
    }
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final body = switch (_phase) {
      _Phase.failed => _Problem(failure: _failure, onClose: _close),
      _Phase.opening => _Opening(onClose: _close),
      _ => _Viewfinder(
        gateway: widget.gateway,
        busy: _phase == _Phase.taking,
        onShoot: _shoot,
        onClose: _close,
      ),
    };
    return Scaffold(
      backgroundColor: colors.inkFixed,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            body,
            // Only in a phone test build; top right, clear of the close
            // button.
            if (widget.diagnostics != null)
              Align(
                alignment: Alignment.topRight,
                child: FractionallySizedBox(
                  widthFactor: 0.6,
                  child: DiagnosticsPanel(diagnostics: widget.diagnostics),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The preview with the outline, the hint, the close and shutter buttons.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({
    required this.gateway,
    required this.busy,
    required this.onShoot,
    required this.onClose,
  });

  final CameraGateway gateway;
  final bool busy;
  final VoidCallback onShoot;
  final VoidCallback onClose;

  /// Share of the screen width the outline takes.
  static const double _outlineShare = 0.72;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        // The preview fills the whole screen, cropped, not stretched. It is a
        // texture: it repaints without rebuilding this tree.
        ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: 1000 * gateway.previewAspect,
              height: 1000,
              child: gateway.buildPreview(),
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth * _outlineShare;
            return Align(
              alignment: const Alignment(0, -0.2),
              child: IgnorePointer(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.m,
                  children: [
                    MugOutline(width: width),
                    PencilCard(
                      carriesText: false,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.m,
                        vertical: AppSpacing.s,
                      ),
                      child: Text(
                        Strings.captureHint,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s),
            child: Tooltip(
              message: Strings.captureClose,
              excludeFromSemantics: true,
              child: PencilStickerButton(
                glyph: PencilGlyph.back,
                label: Strings.captureClose,
                onPressed: onClose,
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.l),
            child: _Shutter(enabled: !busy, onPressed: onShoot),
          ),
        ),
      ],
    );
  }
}

/// The round shutter: a cream disc with a ring, flat.
class _Shutter extends StatelessWidget {
  const _Shutter({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      enabled: enabled,
      label: Strings.captureShutter,
      excludeSemantics: true,
      onTap: enabled ? onPressed : null,
      child: GestureDetector(
        key: const ValueKey('shutter'),
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onPressed : null,
        child: SizedBox(
          width: AppSizes.shutter,
          height: AppSizes.shutter,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colors.cream, width: 4),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs + 2),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: enabled ? colors.cream : colors.inkFixedSoft,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown while the camera starts: the reason for the permission, in plain
/// words, and a way out.
class _Opening extends StatelessWidget {
  const _Opening({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: PencilCard(
              padding: const EdgeInsets.all(AppSpacing.l),
              child: Text(
                Strings.captureOpening,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s),
            child: Tooltip(
              message: Strings.captureClose,
              excludeFromSemantics: true,
              child: PencilStickerButton(
                glyph: PencilGlyph.back,
                label: Strings.captureClose,
                onPressed: onClose,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One plain message and a close button. Never an exception on screen.
class _Problem extends StatelessWidget {
  const _Problem({required this.failure, required this.onClose});

  final CameraFailure failure;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final message = switch (failure) {
      CameraFailure.permissionDenied => Strings.capturePermissionDenied,
      CameraFailure.noCamera => Strings.captureNoCamera,
      CameraFailure.error => Strings.captureError,
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.l,
          children: [
            PencilCard(
              padding: const EdgeInsets.all(AppSpacing.l),
              child: Text(
                message,
                key: const ValueKey('capture-problem'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
            PencilButton(
              key: const ValueKey('capture-close'),
              onPressed: onClose,
              label: Strings.captureClose,
            ),
          ],
        ),
      ),
    );
  }
}
