import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/camera_gateway.dart';
import '../../data/phone_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../screens/settings/printed_panel.dart';
import '../ui_scale.dart';

/// Light status bar icons while a camera page, which is dark, is on screen,
/// and the app's own again when it is left. An annotated region, not one call:
/// `MaterialApp` sets its own style whenever it rebuilds, and the region wins
/// again in the same frame.
class CameraBars extends StatefulWidget {
  const CameraBars({super.key, required this.child});

  final Widget child;

  @override
  State<CameraBars> createState() => _CameraBarsState();
}

class _CameraBarsState extends State<CameraBars> {
  bool _evening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _evening = Theme.of(context).brightness == Brightness.dark;
  }

  // No page below says what it wants, so say it on the way out.
  @override
  void dispose() {
    SystemChrome.setSystemUIOverlayStyle(
      _evening ? AppBars.evening : AppBars.afterCamera,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: AppBars.camera,
    child: widget.child,
  );
}

/// The live preview filling the whole screen, cropped, not stretched. It is a
/// texture: it repaints without rebuilding this tree.
class CameraPreviewFill extends StatelessWidget {
  const CameraPreviewFill({super.key, required this.gateway});

  final CameraGateway gateway;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: ListenableBuilder(
        listenable: gateway.turned ?? const AlwaysStoppedAnimation(0),
        builder: (context, _) => FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: 1000 * gateway.previewAspect,
            height: 1000,
            child: gateway.buildPreview(),
          ),
        ),
      ),
    );
  }
}

/// The Close button, a cross and the word, in the top left corner of a camera
/// screen.
class CameraCloseButton extends StatelessWidget {
  const CameraCloseButton({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: Strings.captureClose,
      excludeFromSemantics: true,
      child: PencilButton(
        glyph: PencilGlyph.close,
        label: Strings.captureClose,
        primary: false,
        tight: true,
        // The bar stays low: the camera's cards need the height.
        stackGlyph: false,
        onPressed: onClose,
      ),
    );
  }
}

/// The round shutter: a cream disc with a ring, flat, and "Take photo" under
/// it. A tap on the word shoots too.
class CaptureShutter extends StatelessWidget {
  const CaptureShutter({
    super.key,
    required this.enabled,
    required this.onPressed,
    this.size = AppSizes.shutter,
    this.wordBeside = false,
  });

  final bool enabled;
  final VoidCallback onPressed;

  /// The width and height of the round part.
  final double size;

  /// The word stands beside the round part, for a view with little height.
  final bool wordBeside;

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
        child: Flex(
          direction: wordBeside ? Axis.horizontal : Axis.vertical,
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            SizedBox(
              width: size,
              height: size,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // Clear: dark round and inside the ring, for a white table.
                  color: context.pencil.clear ? colors.inkFixed : null,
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
            // On its own dark slip, so it reads over any picture.
            Flexible(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.inkFixed.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(AppSpacing.s),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s,
                    vertical: AppSpacing.xs,
                  ),
                  child: Text(
                    Strings.captureShutter,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: colors.cream),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown while the camera starts: the reason for the permission, in plain
/// words, and a way out.
class CameraOpening extends StatelessWidget {
  const CameraOpening({super.key, this.onClose, this.words});

  /// What to say instead of [Strings.captureOpening], which promises that the
  /// photo stays on the phone.
  final String? words;

  /// The close button of this view, or null when the screen has its own.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ScrollsIfTall(
              child: PrintedPanel(
                padding: const EdgeInsets.all(AppSpacing.l),
                child: Text(
                  words ?? Strings.captureOpening,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ),
          ),
        ),
        if (onClose != null)
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s),
              child: CameraCloseButton(onClose: onClose!),
            ),
          ),
      ],
    );
  }
}

/// One plain message and a close button, and any [extra] buttons above it.
/// The message scrolls; the buttons always show. Never an exception on screen.
class CameraProblem extends StatelessWidget {
  const CameraProblem({
    super.key,
    required this.failure,
    this.onClose,
    this.extra = const [],
    this.note,
  });

  final CameraFailure failure;

  /// The close button, or null when the screen has its own.
  final VoidCallback? onClose;
  final List<Widget> extra;

  /// Shown under the message, or null.
  final Widget? note;

  @override
  Widget build(BuildContext context) {
    final message = switch (failure) {
      CameraFailure.permissionDenied => Strings.capturePermissionDenied,
      CameraFailure.noCamera => Strings.captureNoCamera,
      CameraFailure.error => Strings.captureError,
    };
    final large = UiScale.textFactorOf(context) >= UiScale.roomyTextFactor;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(large ? AppSpacing.s : AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: large ? AppSpacing.s : AppSpacing.l,
          children: [
            Flexible(
              child: ScrollsIfTall(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.s,
                  children: [
                    PrintedPanel(
                      padding: EdgeInsets.all(
                        large ? AppSpacing.m : AppSpacing.l,
                      ),
                      child: Text(
                        message,
                        key: const ValueKey('capture-problem'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                    ?note,
                  ],
                ),
              ),
            ),
            // Only Android can open its settings page for the app.
            if (failure == CameraFailure.permissionDenied &&
                defaultTargetPlatform == TargetPlatform.android)
              const _SettingsButton(),
            ...extra,
            if (onClose != null)
              PencilButton(
                key: const ValueKey('capture-close'),
                primary: false,
                onPressed: onClose,
                label: Strings.captureClose,
              ),
          ],
        ),
      ),
    );
  }
}

/// Opens the phone's settings page of this app, where the camera is switched
/// on. Goes away if the phone cannot do that: the message still says how.
class _SettingsButton extends StatefulWidget {
  const _SettingsButton();

  @override
  State<_SettingsButton> createState() => _SettingsButtonState();
}

class _SettingsButtonState extends State<_SettingsButton> {
  bool _missing = false;

  Future<void> _open() async {
    if (await openPhoneSettings() || !mounted) return;
    setState(() => _missing = true);
  }

  @override
  Widget build(BuildContext context) => _missing
      ? const SizedBox.shrink()
      : PencilButton(
          key: const ValueKey('camera-settings'),
          index: 3,
          onPressed: _open,
          label: Strings.captureOpenSettings,
          maxLines: 3,
        );
}

/// Scrolls [child] when it does not fit, with the bar at the side showing
/// that there is more.
class ScrollsIfTall extends StatefulWidget {
  const ScrollsIfTall({super.key, required this.child});

  final Widget child;

  @override
  State<ScrollsIfTall> createState() => _ScrollsIfTallState();
}

class _ScrollsIfTallState extends State<ScrollsIfTall> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scroll = SingleChildScrollView(
      controller: _controller,
      child: widget.child,
    );
    // With normal text it looks as it always did.
    if (UiScale.textFactorOf(context) < UiScale.roomyTextFactor) return scroll;
    return Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      child: scroll,
    );
  }
}
