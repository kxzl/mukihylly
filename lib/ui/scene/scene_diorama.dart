import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/scene_art_source.dart';
import '../../models/scene_art.dart';
import '../../theme/app_theme.dart';

/// The pop-up diorama of one scene in one mode: the sky, then the strips from
/// back to front, each anchored as the scene list says. It fills the space it
/// is given and takes no taps.
///
/// Every layer is its own [RepaintBoundary] and is decoded at the size it is
/// drawn. There is no `Opacity`, shadow or blur. With [scroll] set, the middle
/// strips slide a little with the scroll offset (see [parallaxFactor]); the
/// sky, the front strip and strips that sit on the page bottom stay put. Under
/// Reduced motion nothing slides and [scroll] is not listened to.
///
/// The layers are children of the [ValueListenableBuilder]s, so a scroll moves
/// the layers but rebuilds no list and no picture.
class SceneDiorama extends StatelessWidget {
  const SceneDiorama({super.key, required this.art, this.scroll});

  /// The layers to draw, from [SceneArtSet.forBrightness].
  final SceneArt art;

  /// The scroll offset of the page's list, in logical pixels, or null for a
  /// still scene.
  final ValueListenable<double>? scroll;

  /// The scroll offset after which the layers stop sliding.
  static const double maxScroll = 400;

  /// [offset] limited to 0 up to [maxScroll]. A bounce past the top slides
  /// nothing.
  static double clampScroll(double offset) =>
      offset < 0 ? 0 : (offset > maxScroll ? maxScroll : offset);

  /// Slide per scrolled pixel of the back and of the front-most middle strip.
  static const double backFactor = 0.04;
  static const double frontFactor = 0.08;

  /// How far strip [index] of [art] slides per scrolled pixel. Zero for the
  /// front strip and those after it, and for a strip on the page bottom: it
  /// has no room to slide up without opening a gap. Layers further back slide
  /// less than those in front of them.
  static double parallaxFactor(SceneArt art, int index) {
    if (index >= art.front || art.strips[index].touchesBottom) return 0;
    if (art.front <= 1) return frontFactor;
    final t = index / (art.front - 1);
    return backFactor + (frontFactor - backFactor) * t;
  }

  /// Asset path of a scene picture.
  static String assetPath(String file) => '$sceneAssetFolder$file';

  /// The width of the page the diorama fills: the width it is given, or the
  /// screen's when that is unbounded.
  static double pageWidth(BoxConstraints constraints, Size screen) =>
      constraints.hasBoundedWidth ? constraints.maxWidth : screen.width;

  /// The sky of [art] on a page [width] dp wide at pixel [ratio]. The sky is
  /// soft, so it is decoded at half the page's pixel width.
  static ImageProvider skyImage(SceneArt art, double width, double ratio) =>
      ResizeImage(
        AssetImage(assetPath(art.sky)),
        width: (width * ratio / 2).ceil(),
      );

  /// Strip [index] of [art] on a page [width] dp wide at pixel [ratio],
  /// decoded at the width it is drawn.
  static ImageProvider stripImage(
    SceneArt art,
    int index,
    double width,
    double ratio,
  ) {
    final strip = art.strips[index];
    return ResizeImage(
      AssetImage(assetPath(strip.file)),
      width: (strip.w * width * ratio).ceil(),
    );
  }

  /// Every picture [SceneDiorama] draws for [art] on a page [width] dp wide
  /// at pixel [ratio], the sky first: the same providers, so the same image
  /// cache keys (see `ScenePrecache`).
  static List<ImageProvider> layerImages(
    SceneArt art,
    double width,
    double ratio,
  ) => [
    skyImage(art, width, ratio),
    for (var i = 0; i < art.strips.length; i++)
      stripImage(art, i, width, ratio),
  ];

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final listenable = context.appMotion.reduced ? null : scroll;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = pageWidth(constraints, size);
            final height = constraints.hasBoundedHeight
                ? constraints.maxHeight
                : size.height;
            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  key: const ValueKey('diorama-sky'),
                  child: _Picture(
                    image: skyImage(art, width, ratio),
                    fit: BoxFit.cover,
                  ),
                ),
                for (var i = 0; i < art.strips.length; i++)
                  _strip(i, width, height, ratio, listenable),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _strip(
    int index,
    double width,
    double height,
    double ratio,
    ValueListenable<double>? listenable,
  ) {
    final strip = art.strips[index];
    final stripWidth = strip.w * width;
    final picture = _Picture(
      image: stripImage(art, index, width, ratio),
      fit: BoxFit.fitWidth,
    );
    final factor = parallaxFactor(art, index);
    return Positioned(
      key: ValueKey('diorama-strip-$index'),
      left: strip.x * width,
      bottom: strip.y * height,
      width: stripWidth,
      child: listenable == null || factor == 0
          ? picture
          : ValueListenableBuilder<double>(
              valueListenable: listenable,
              child: picture,
              builder: (context, offset, child) => Transform.translate(
                offset: Offset(0, -clampScroll(offset) * factor),
                child: child,
              ),
            ),
    );
  }
}

/// One scene picture on its own repaint boundary, decoded at the size its
/// [image] asks for. A picture that is missing or fails to decode draws
/// nothing.
class _Picture extends StatelessWidget {
  const _Picture({required this.image, required this.fit});

  final ImageProvider image;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Image(
        image: image,
        fit: fit,
        alignment: Alignment.bottomCenter,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
      ),
    );
  }
}
