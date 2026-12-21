// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/camera_gateway.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';

/// The live preview filling the whole screen, cropped, not stretched. It is a
/// texture: it repaints without rebuilding this tree.
class CameraPreviewFill extends StatelessWidget {
  const CameraPreviewFill({super.key, required this.gateway});

  final CameraGateway gateway;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 1000 * gateway.previewAspect,
          height: 1000,
          child: gateway.buildPreview(),
        ),
      ),
    );
  }
}

/// The close (cross) sticker in the top left corner of a camera screen.
class CameraCloseButton extends StatelessWidget {
  const CameraCloseButton({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: Strings.captureClose,
      excludeFromSemantics: true,
      child: PencilStickerButton(
        glyph: PencilGlyph.close,
        label: Strings.captureClose,
        onPressed: onClose,
      ),
    );
  }
}

/// The round shutter: a cream disc with a ring, flat.
class CaptureShutter extends StatelessWidget {
  const CaptureShutter({
    super.key,
    required this.enabled,
    required this.onPressed,
    this.size = AppSizes.shutter,
  });

  final bool enabled;
  final VoidCallback onPressed;

  /// The width and height of the shutter.
  final double size;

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
          width: size,
          height: size,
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
class CameraOpening extends StatelessWidget {
  const CameraOpening({super.key, this.onClose});

  /// The close button of this view, or null when the screen has its own.
  final VoidCallback? onClose;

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

/// One plain message and a close button, and any [extra] buttons below them.
/// Never an exception on screen.
class CameraProblem extends StatelessWidget {
  const CameraProblem({
    super.key,
    required this.failure,
    required this.onClose,
    this.extra = const [],
  });

  final CameraFailure failure;
  final VoidCallback onClose;
  final List<Widget> extra;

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
            ...extra,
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
