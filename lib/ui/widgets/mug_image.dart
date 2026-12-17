// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import 'cutout_tone.dart';

/// A mug picture in a square frame of [size], whatever the size of the source.
///
/// A `null` [image] or one that fails to load shows a flat placeholder. The
/// frame has no fill, so the picture sits on whatever paper is under it.
/// With gaplessPlayback on, a recycled tile can briefly show the previous
/// picture, so callers key tiles by mug id.
class MugImage extends StatelessWidget {
  const MugImage({
    super.key,
    required this.image,
    required this.size,
    this.print = false,
    this.cutout = false,
    this.greyed = false,
  }) : assert(size > 0);

  /// True to grey out a [cutout] picture: the mug is not owned (see
  /// [cutoutMatrix]). Ignored for a picture that is not a cut-out.
  final bool greyed;

  /// True when [image] is a baked paper cut-out (see `PackEntry.cutout`):
  /// transparent outside its paper margin, with its own pencil edge and flat
  /// shadow. It is drawn bare, with no white print card and no clip, even when
  /// [print] is set. With [print] it stands in the footprint of a die-cut
  /// pencil mug: the square above the slot room, at the top of the frame.
  /// Without it, it fills the whole square. At night it is darkened a little
  /// ([BookTokens.cutoutNightTint]) so its pale paper does not glow. One colour
  /// filter on the image paint does both that and [greyed]: no layer.
  final bool cutout;

  /// True to set the picture on a small white print that stands on a tab
  /// ([PencilMugPrint]): the pop-up look of a photo until it has a cut-out
  /// mask (owner decision D7). The frame is the same square.
  final bool print;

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
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final pixels = (size * dpr).ceil();
    if (cutout && source != null) {
      // The pencil mug's footprint: everything above the slot room.
      final side = print ? size - PencilPopUp.mugSlotRoom : size;
      final px = (side * dpr).ceil();
      return SizedBox.square(
        dimension: size,
        child: Align(
          alignment: Alignment.topCenter,
          child: _CutoutPicture(
            image: ResizeImage(
              source,
              width: px,
              height: px,
              policy: ResizeImagePolicy.fit,
            ),
            side: side,
            filter: cutoutFilter(owned: !greyed, dark: context.pencil.isDark),
            placeholder: placeholder,
          ),
        ),
      );
    }
    if (print && source != null) {
      final photo = PencilMugPrint.photoRect(size);
      return PencilMugPrint(
        size: size,
        child: Image(
          image: ResizeImage(
            source,
            width: (photo.width * dpr).ceil(),
            height: (photo.height * dpr).ceil(),
            policy: ResizeImagePolicy.fit,
          ),
          width: photo.width,
          height: photo.height,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => placeholder,
        ),
      );
    }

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

/// The cut-out picture of [MugImage]: drawn as a box decoration so its colour
/// filter sits on the image paint itself (the `Image` widget has none, and a
/// `ColorFiltered` widget would open a layer). A picture that fails to load
/// shows [placeholder].
class _CutoutPicture extends StatefulWidget {
  const _CutoutPicture({
    required this.image,
    required this.side,
    required this.filter,
    required this.placeholder,
  });

  final ImageProvider image;
  final double side;
  final ColorFilter? filter;
  final Widget placeholder;

  @override
  State<_CutoutPicture> createState() => _CutoutPictureState();
}

class _CutoutPictureState extends State<_CutoutPicture> {
  bool _failed = false;

  @override
  void didUpdateWidget(_CutoutPicture old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _failed = false;
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.side;
    if (_failed) {
      return SizedBox.square(dimension: side, child: widget.placeholder);
    }
    return SizedBox.square(
      dimension: side,
      child: DecoratedBox(
        decoration: BoxDecoration(
          image: DecorationImage(
            image: widget.image,
            fit: BoxFit.contain,
            colorFilter: widget.filter,
            onError: (_, _) {
              if (mounted) setState(() => _failed = true);
            },
          ),
        ),
      ),
    );
  }
}
