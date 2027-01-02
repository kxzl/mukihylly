import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/camera_gateway.dart';
import '../../data/capture_diagnostics.dart';
import '../../data/photo_picker.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../widgets/camera_parts.dart';
import '../widgets/camera_session.dart';
import '../widgets/diagnostics_panel.dart';
import '../widgets/mug_outline.dart';
import 'settings/printed_panel.dart';

/// Guided capture: a full-screen camera preview with the mug outline in the
/// middle and a round shutter. Closing returns null; a photo returns the path
/// of the JPEG file, a `String` (`Navigator.pop`). The caller owns that file.
/// With [pickPhoto] a photo can also come from the gallery, and is returned as
/// a [File]: it may be the user's own, so the caller never deletes it, and
/// lets it go with [discardPhoto].
///
/// Nothing here runs before the screen is opened. The camera is released when
/// the screen closes and when the app goes to the background, and opened again
/// when the app comes back ([CameraSession]). The screen locks to portrait
/// while it is open.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({
    super.key,
    required this.gateway,
    required this.openingText,
    required this.hintText,
    this.diagnostics,
    this.pickPhoto,
    this.discardPhoto,
    this.zoomChoice = false,
  }) : assert((pickPhoto == null) == (discardPhoto == null));

  /// The words while the camera starts and under the outline. No default:
  /// [Strings.captureOpening] says that the photo stays on the phone, which a
  /// page that sends it must not say.
  final String openingText;
  final String hintText;

  /// Shows a 1x and a 2x button when the camera can zoom.
  final bool zoomChoice;

  /// The camera. The screen opens it and disposes it.
  final CameraGateway gateway;

  /// The readout of a phone test build, or null.
  final CaptureDiagnostics? diagnostics;

  /// [CaptureServices.pickPhoto], or null for a page without the gallery.
  final Future<File?> Function()? pickPhoto;

  /// [CaptureServices.discardPhoto].
  final Future<void> Function(File file)? discardPhoto;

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
    fetchingPhoto.addListener(_fetchChanged);
    initCamera();
  }

  @override
  void dispose() {
    fetchingPhoto.removeListener(_fetchChanged);
    disposeCamera();
    super.dispose();
  }

  /// The gallery is open.
  bool _picking = false;

  @override
  bool get galleryOpen => _picking && !fetchingPhoto.value;

  void _fetchChanged() => setState(() {});

  /// Why the last try to get a photo from the gallery failed, or null.
  String? _galleryProblem;

  /// What there is to say about the gallery, or null.
  String? get _galleryNote =>
      _picking && fetchingPhoto.value ? Strings.fetchingPhoto : _galleryProblem;

  Future<void> _shoot() async {
    if (_picking) return;
    if (_galleryProblem != null) setState(() => _galleryProblem = null);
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

  Future<void> _pick() async {
    if (_picking || phase == CameraPhase.taking) return;
    setState(() {
      _picking = true;
      _galleryProblem = null;
    });
    File? file;
    try {
      file = await widget.pickPhoto!();
    } catch (e) {
      diagnostics?.event('gallery pick failed: $e');
      if (mounted) setState(() => _galleryProblem = photoPickProblem(e));
    }
    if (mounted) setState(() => _picking = false);
    if (file == null) return;
    // Closed meanwhile: nobody takes the file.
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
      unawaited(widget.discardPhoto!(file));
      return;
    }
    Navigator.of(context).pop(file);
  }

  void _close() => Navigator.of(context).pop();

  Future<void> _zoom(double level) async {
    await gateway.setZoom(level);
    if (mounted) setState(() {});
  }

  /// 1x and 2x (less on a camera that cannot do 2x), or null.
  Widget? _zoomButtons() {
    if (!widget.zoomChoice || gateway.maxZoom <= 1) return null;
    final busy = _picking || phase == CameraPhase.taking;
    final close = math.min(2.0, gateway.maxZoom);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpacing.s,
      children: [
        for (final (index, level) in [1.0, close].indexed)
          _ZoomChip(
            key: ValueKey('capture-zoom-$index'),
            index: index,
            level: level,
            selected: (gateway.zoom >= (1 + close) / 2) == (index == 1),
            onTap: busy ? null : () => _zoom(level),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final gallery = widget.pickPhoto == null
        ? null
        : PencilButton(
            key: const ValueKey('capture-gallery'),
            index: 1,
            primary: false,
            onPressed: _picking || phase == CameraPhase.taking ? null : _pick,
            label: Strings.scanChoosePhoto,
            maxLines: 3,
          );
    final note = _galleryNote;
    final body = switch (phase) {
      CameraPhase.failed => CameraProblem(
        failure: failure,
        onClose: _close,
        note: note == null ? null : _Hint(note, live: true),
        extra: [?gallery],
      ),
      CameraPhase.opening => CameraOpening(
        onClose: _close,
        words: widget.openingText,
      ),
      _ => _Viewfinder(
        gateway: widget.gateway,
        busy: phase == CameraPhase.taking || _picking,
        note: note,
        gallery: gallery,
        onShoot: _shoot,
        onClose: _close,
        zoom: _zoomButtons(),
        hint: widget.hintText,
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

/// A zoom button. It shows "2x"; a screen reader also says the word zoom.
class _ZoomChip extends StatelessWidget {
  const _ZoomChip({
    super.key,
    required this.index,
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final double level;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final times = Strings.zoomTimes(level);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: Strings.zoomSpoken(times),
      excludeSemantics: true,
      onTap: onTap,
      child: PencilChip(
        index: index,
        label: times,
        selected: selected,
        onSelected: onTap == null ? null : (_) => onTap!(),
      ),
    );
  }
}

/// The preview with the outline, the hint, the close and shutter buttons.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({
    required this.hint,
    this.zoom,
    required this.gateway,
    required this.busy,
    required this.onShoot,
    required this.onClose,
    required this.note,
    this.gallery,
  });

  /// The words under the outline.
  final String hint;

  /// The zoom buttons above the shutter, or null.
  final Widget? zoom;

  final CameraGateway gateway;
  final bool busy;
  final VoidCallback onShoot;
  final VoidCallback onClose;

  /// Shown in place of the hint, or null.
  final String? note;

  /// The button under the shutter, or null.
  final Widget? gallery;

  /// Share of the screen width the outline takes.
  static const double _outlineShare = 0.72;

  /// The most of the height left to it, on a wide view.
  static const double _outlineHeight = 0.7;

  @override
  Widget build(BuildContext context) {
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
                              _Hint(note ?? hint, live: note != null),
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.m,
                children: [
                  ?zoom,
                  CaptureShutter(enabled: !busy, onPressed: onShoot),
                  if (gallery case final Widget button)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.m,
                      ),
                      child: button,
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Words on a paper slip over the camera page.
class _Hint extends StatelessWidget {
  const _Hint(this.words, {this.live = false});

  final String words;

  /// Read out by a screen reader when it appears.
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: live,
      child: PrintedPanel(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        child: Text(
          words,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }
}
