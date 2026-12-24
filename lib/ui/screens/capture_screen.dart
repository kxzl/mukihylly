import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/camera_gateway.dart';
import '../../data/capture_diagnostics.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../widgets/camera_parts.dart';
import '../widgets/camera_session.dart';
import '../widgets/diagnostics_panel.dart';
import '../widgets/mug_outline.dart';
import 'settings/printed_panel.dart';

/// Guided capture: a full-screen camera preview with the mug outline in the
/// middle and a round shutter. Closing returns null; a photo returns the path
/// of the JPEG file (`Navigator.pop`). The caller owns that file.
///
/// Nothing here runs before the screen is opened. The camera is released when
/// the screen closes and when the app goes to the background, and opened again
/// when the app comes back ([CameraSession]). The screen locks to portrait
/// while it is open.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, required this.gateway, this.diagnostics});

  /// The camera. The screen opens it and disposes it.
  final CameraGateway gateway;

  /// The readout of a phone test build, or null.
  final CaptureDiagnostics? diagnostics;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver, CameraSession<CaptureScreen> {
  @override
  CameraGateway get gateway => widget.gateway;

  @override
  CaptureDiagnostics? get diagnostics => widget.diagnostics;

  @override
  void initState() {
    super.initState();
    initCamera();
  }

  @override
  void dispose() {
    disposeCamera();
    super.dispose();
  }

  Future<void> _shoot() async {
    final path = await takePhoto();
    if (path == null) return;
    // Closed while the shot was taken: the page may still be sliding away. A
    // second pop would close the page below, and nobody takes the file.
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
      unawaited(File(path).delete().then<void>((_) {}, onError: (Object _) {}));
      return;
    }
    Navigator.of(context).pop(path);
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final body = switch (phase) {
      CameraPhase.failed => CameraProblem(failure: failure, onClose: _close),
      CameraPhase.opening => CameraOpening(onClose: _close),
      _ => _Viewfinder(
        gateway: widget.gateway,
        busy: phase == CameraPhase.taking,
        onShoot: _shoot,
        onClose: _close,
      ),
    };
    return CameraBars(
      child: Scaffold(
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

  /// The most of the height left to it, on a wide view.
  static const double _outlineHeight = 0.7;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreviewFill(gateway: gateway),
        // Close, the outline with its hint, and the shutter each have their
        // own room, so large text puts none over another.
        Column(
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s),
                child: CameraCloseButton(onClose: onClose),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final width = math.min(
                    box.maxWidth * _outlineShare,
                    math.max(100.0, box.maxHeight * _outlineHeight),
                  );
                  // On a short view (large text, a small window) the outline
                  // and the hint shrink together instead of overflowing.
                  return IgnorePointer(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: box.maxWidth,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            spacing: AppSpacing.m,
                            children: [
                              MugOutline(width: width),
                              PrintedPanel(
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
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(
                top: AppSpacing.s,
                bottom: AppSpacing.l,
              ),
              child: CaptureShutter(enabled: !busy, onPressed: onShoot),
            ),
          ],
        ),
      ],
    );
  }
}
