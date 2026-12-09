// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';

/// A mug picture in a square frame of [size], whatever the size of the source.
///
/// A `null` [image] or one that fails to load shows a flat placeholder. The
/// frame has no fill, so the picture sits on whatever paper is under it.
/// With gaplessPlayback on, a recycled tile can briefly show the previous
/// picture, so callers key tiles by mug id.
class MugImage extends StatelessWidget {
  const MugImage({super.key, required this.image, required this.size})
    : assert(size > 0);

  /// A local picture (asset, file or memory), never a URL. It must not be a
  /// [ResizeImage] already.
  final ImageProvider? image;

  /// Width and height of the frame, in logical pixels.
  final double size;

  static const BorderRadius _corners = BorderRadius.all(
    Radius.circular(AppRadii.m),
  );

  @override
  Widget build(BuildContext context) {
    final placeholder = Center(
      child: PencilIcon(PencilGlyph.mug, size: size / 2),
    );
    final source = image;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();

    // The frame stays square: Align absorbs a width or height forced by the
    // parent, and AspectRatio shrinks both sides if the parent is below [size].
    return Align(
      widthFactor: 1,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: size, maxHeight: size),
        child: AspectRatio(
          aspectRatio: 1,
          child: DecoratedBox(
            // No tile colour of its own: the mug is a cut-out that sits on the
            // paper or on a kit card, never a second frame inside one.
            decoration: const BoxDecoration(borderRadius: _corners),
            child: source == null
                ? placeholder
                // A hard edge: no anti-aliased clip on scrolling content.
                : ClipRRect(
                    borderRadius: _corners,
                    clipBehavior: Clip.hardEdge,
                    child: Image(
                      // `fit` keeps the aspect ratio and never upscales. The
                      // default policy would stretch the picture to a square.
                      image: ResizeImage(
                        source,
                        width: pixels,
                        height: pixels,
                        policy: ResizeImagePolicy.fit,
                      ),
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
