import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/pack_file.dart' show MugFoot;
import '../../theme/app_theme.dart';
import '../book/paper_shadow.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import 'cutout_tone.dart';
import 'picture_rings.dart';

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
    this.foot,
    this.greyed = false,
  }) : assert(size > 0);

  /// True to grey the picture out: the mug is not owned (see [cutoutMatrix]).
  /// It holds for every catalog picture, a cut-out or a plain one on its
  /// print card, so a list never mixes grey and colour for no reason. One
  /// colour filter on the image paint, no layer. The caller never sets it for
  /// the user's own photo.
  final bool greyed;

  /// True when [image] is a baked paper cut-out (see `PackEntry.cutout`):
  /// transparent outside its paper margin, with its own pencil edge and flat
  /// shadow. It is drawn bare, with no white print card and no clip, even when
  /// [print] is set. With [print] it stands in the footprint of a die-cut
  /// pencil mug: the square above the slot room, at the top of the frame.
  /// Without it, it fills the whole square. At night it is darkened a little
  /// ([BookTokens.cutoutNightTint]) so its pale paper does not glow. The one
  /// colour filter does both that and [greyed]. A cut-out brings its own
  /// shadow, so it hands the `StandUp` an empty outline ([_CutoutSilhouette]).
  final bool cutout;

  /// Set for a [cutout] that is only the china, with no paper and no shadow of
  /// its own (`PackEntry.foot`): the hatched shadow is drawn under this foot,
  /// behind the picture. Null for a paper cut-out (an older pack, the user's
  /// own photo), which is drawn as baked.
  final MugFoot? foot;

  /// True to set the picture on a small white print that stands on a tab
  /// ([PencilMugPrint]): the pop-up look of a photo until it has a cut-out
  /// mask (owner decision D7). The frame is the same square.
  final bool print;

  /// A local picture (asset, file or memory), never a URL. It must not be a
  /// [ResizeImage] already.
  final ImageProvider? image;

  /// Width and height of the frame, in logical pixels.
  final double size;

  /// What a mug picture of [size] loads for [image]: the same provider [build]
  /// draws, for a caller that waits until it is decoded.
  static ImageProvider providerFor(
    ImageProvider image, {
    required double size,
    required double devicePixelRatio,
    bool cutout = false,
    bool print = false,
    MugFoot? foot,
  }) {
    var width = size;
    var height = size;
    if (cutout) {
      if (print || foot != null) {
        width = height = size - PencilPopUp.mugSlotRoom;
      }
    } else if (print) {
      final photo = PencilMugPrint.photoRect(size);
      width = photo.width;
      height = photo.height;
    }
    return ResizeImage(
      image,
      width: (width * devicePixelRatio).ceil(),
      height: (height * devicePixelRatio).ceil(),
      policy: ResizeImagePolicy.fit,
    );
  }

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
    final resized = source == null
        ? null
        : providerFor(
            source,
            size: size,
            devicePixelRatio: dpr,
            cutout: cutout,
            print: print,
            foot: foot,
          );
    if (cutout && source != null) {
      final foot = this.foot;
      // The pencil mug's footprint: everything above the slot room. A close cut
      // always leaves that room, for the shadow under its foot.
      final side = print || foot != null
          ? size - PencilPopUp.mugSlotRoom
          : size;
      Widget edged(Widget picture) => context.pencil.clear
          ? PictureEdge(image: source, side: side, child: picture)
          : picture;
      return SizedBox.square(
        dimension: size,
        child: Align(
          alignment: Alignment.topCenter,
          child: _CutoutSilhouette(
            child: CustomPaint(
              painter: foot == null
                  ? null
                  : FootShadowPainter(context.pencil, foot),
              child: edged(
                _FilteredPicture(
                  image: resized!,
                  width: side,
                  height: side,
                  filter: cutoutFilter(
                    owned: !greyed,
                    dark: context.pencil.isDark && !context.pencil.clear,
                    china: foot != null,
                  ),
                  placeholder: placeholder,
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (print && source != null) {
      final photo = PencilMugPrint.photoRect(size);
      return PencilMugPrint(
        size: size,
        child: greyed
            ? _FilteredPicture(
                image: resized!,
                width: photo.width,
                height: photo.height,
                filter: cutoutFilter(owned: false, dark: false),
                placeholder: placeholder,
              )
            : Image(
                image: resized!,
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
            // paper or on a kit card, never a second frame inside one. Only
            // the Clear look frames a photo that is no cut-out: a white
            // background on white paper has no edge.
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: _corners,
              border: context.pencil.clear && resized != null
                  ? Border.all(
                      color: context.pencil.colors.ink,
                      width: PencilTokens.lineWidth,
                    )
                  : null,
            ),
            child: resized == null
                ? placeholder
                // A hard edge: no anti-aliased clip on scrolling content.
                : ClipRRect(
                    borderRadius: _corners,
                    clipBehavior: Clip.hardEdge,
                    child: greyed
                        ? _FilteredPicture(
                            image: resized,
                            width: size,
                            height: size,
                            filter: cutoutFilter(owned: false, dark: false),
                            placeholder: placeholder,
                          )
                        : Image(
                            // `fit` keeps the aspect ratio and never upscales.
                            // The default policy would stretch it to a square.
                            image: resized,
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

/// A cut-out brings its own shadow, so it tells the `StandUp` it stands in
/// that its outline is empty. A mug that had claimed the slot (the pencil
/// placeholder, before the pack opened) then no longer leaves its shadow
/// behind: the claim makes the shadow repaint.
class _CutoutSilhouette extends StatelessWidget implements PaperSilhouette {
  const _CutoutSilhouette({required this.child});

  final Widget child;

  @override
  Path? silhouetteFor(Size size, PencilStyle style) => null;

  @override
  Widget build(BuildContext context) {
    PaperShadowCast.claim(context, this);
    return child;
  }
}

/// Paints the shadow of a close-cut mug that stands on [foot] in its square.
class FootShadowPainter extends CustomPainter {
  const FootShadowPainter(this.style, this.foot);

  final PencilStyle style;
  final MugFoot foot;

  @override
  void paint(Canvas canvas, Size size) => paintFootShadow(
    canvas,
    style,
    left: foot.left * size.width,
    right: foot.right * size.width,
    y: foot.row * size.height,
  );

  @override
  bool shouldRepaint(FootShadowPainter old) =>
      old.style != style || old.foot != foot;
}

/// A picture of [MugImage] with a colour filter (grey, night tone): drawn as a
/// box decoration so the filter sits on the image paint itself (the `Image`
/// widget has none, and a `ColorFiltered` widget would open a layer). A
/// picture that fails to load shows [placeholder].
class _FilteredPicture extends StatefulWidget {
  const _FilteredPicture({
    required this.image,
    required this.width,
    required this.height,
    required this.filter,
    required this.placeholder,
  });

  final ImageProvider image;
  final double width;
  final double height;
  final ColorFilter? filter;
  final Widget placeholder;

  @override
  State<_FilteredPicture> createState() => _FilteredPictureState();
}

class _FilteredPictureState extends State<_FilteredPicture> {
  bool _failed = false;

  @override
  void didUpdateWidget(_FilteredPicture old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _failed = false;
  }

  /// The image stream reports a failure in its own time, never inside a build,
  /// but a stream that already holds an error may call at once: wait a frame.
  void _fail() {
    scheduleMicrotask(() {
      if (mounted && !_failed) setState(() => _failed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: _failed
          ? widget.placeholder
          : DecoratedBox(
              decoration: BoxDecoration(
                image: DecorationImage(
                  image: widget.image,
                  fit: BoxFit.contain,
                  colorFilter: widget.filter,
                  onError: (_, _) => _fail(),
                ),
              ),
            ),
    );
  }
}
