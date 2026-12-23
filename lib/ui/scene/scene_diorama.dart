import 'dart:io' show File;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/scene_art_source.dart';
import '../../models/scene_art.dart';
import '../../theme/app_theme.dart';
import '../book/paper_shadow.dart';
import '../book/stand_up.dart';
import '../motion/motion_pose.dart';
import '../motion/motion_pose_box.dart';

/// Which layers of a scene a [SceneDiorama] draws.
enum SceneLayers {
  /// The sky and every strip: the whole scene behind the page.
  all,

  /// The sky and the strips before [SceneArt.front]: the part behind the
  /// page body, when a `SceneFront` draws the rest in front of it.
  back,

  /// Only [SceneArt.front] and the strips after it, without the sky: the
  /// part a `SceneFront` draws in front of the page body.
  front,

  /// Only the sky: a book page's back wall (`BookPage`). Nothing for an
  /// open sky ([SceneArt.open]): that one stands with the strips.
  wall,

  /// The strips before [SceneArt.front], without the sky, each standing up
  /// as a pop-up piece (`StandUp`, far then mid) with its book parallax,
  /// lean and flat shadow mask: the stage of a book page.
  strips,

  /// [strips] with every strip, for a page whose front does not fit in
  /// front of the body (wide, landscape).
  allStrips;

  /// True for the parts of a book page, where strips stand up as pieces.
  bool get isBook => this == wall || this == strips || this == allStrips;
}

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
  const SceneDiorama({
    super.key,
    required this.art,
    this.scroll,
    this.standUp,
    this.layers = SceneLayers.all,
    this.frontExtent,
  });

  /// Told how far up from the page bottom the front strips reach, as they
  /// are laid out (each strip's bottom offset plus its drawn height), for
  /// the inset of the lists under a `SceneFront`. Only a `front` diorama
  /// reports.
  final SceneFrontExtent? frontExtent;

  /// Which layers to draw. A strip keeps its place, its picture and its
  /// stand-up timing whichever part draws it, so a `back` and a `front`
  /// diorama of one scene in one box draw exactly what `all` draws.
  final SceneLayers layers;

  /// True when this diorama draws strip [index] of [art].
  bool drawsStrip(int index) => switch (layers) {
    SceneLayers.all || SceneLayers.allStrips => true,
    SceneLayers.back || SceneLayers.strips => index < art.front,
    SceneLayers.front => index >= art.front,
    SceneLayers.wall => false,
  };

  /// True when this diorama draws the sky as the page's back or its wall.
  bool get drawsSky =>
      layers == SceneLayers.all ||
      layers == SceneLayers.back ||
      (layers == SceneLayers.wall && !art.open);

  /// True when this diorama stands an open sky ([SceneArt.open]) on the stage
  /// behind the strips. It covers the wall panel and its frame, and moves as
  /// the wall does.
  bool get drawsOpenSky =>
      art.open &&
      (layers == SceneLayers.strips || layers == SceneLayers.allStrips);

  /// The layers to draw, from [SceneArtSet.forBrightness].
  final SceneArt art;

  /// The scroll offset of the page's list, in logical pixels, or null for a
  /// still scene.
  final ValueListenable<double>? scroll;

  /// With an animation, the scene stands up as a pop-up page: the sky fades
  /// in and the strips rise from the fold one after the other, back to
  /// front, as the pop-up items do ([standUpTiming]). The fade is the
  /// picture's own paint alpha (`Image.opacity`, no opacity layer); only the
  /// strips' rise is a transform ([RisePose]). Null draws the scene at rest,
  /// as plain pictures.
  final Animation<double>? standUp;

  /// How long the stand-up of [art] takes with [motion]: the pop-up stagger
  /// over the sky and every strip, done within `AppMotion.popSettle`.
  static Duration standUpDuration(SceneArt art, AppMotion motion) =>
      motion.popUpTotal(art.strips.length + 1);

  /// The part of the stand-up that layer [layer] (0 the sky, then the strips
  /// from back to front) plays in, with the pop-up curve.
  static Curve standUpTiming(SceneArt art, int layer, AppMotion motion) {
    final count = art.strips.length + 1;
    final total = motion.popUpTotal(count).inMicroseconds;
    final delay = motion.popUpDelay(layer, count).inMicroseconds;
    final end = delay + motion.popUp.inMicroseconds;
    return Interval(
      delay / total,
      end >= total ? 1.0 : end / total,
      curve: motion.popCurve,
    );
  }

  /// Layer [layer] (0 the sky, then the strips) drawn from [image]: plain
  /// at rest; in the stand-up it fades with its paint alpha, and a strip
  /// also rises in a [MotionPoseBox] that changes the transform only.
  Widget _layer(
    BuildContext context,
    int layer,
    ImageProvider image,
    BoxFit fit,
  ) {
    final animation = standUp;
    if (animation == null) return _Picture(image: image, fit: fit);
    final timing = standUpTiming(art, layer, AppMotion.of(context));
    final window = timing is Interval ? timing : const Interval(0, 1);
    final picture = _Picture(
      image: image,
      fit: fit,
      // Linear over the layer's window: no overshoot past full alpha.
      opacity: CurvedAnimation(
        parent: animation,
        curve: Interval(window.begin, window.end),
      ),
    );
    // The sky only fades: a full-page sky that tips reads as the page
    // moving, not as a cut-out standing up.
    if (layer == 0) return picture;
    return MotionPoseBox(
      animation: animation,
      pose: RisePose(timing),
      child: picture,
    );
  }

  /// The scroll offset after which the layers stop sliding.
  static const double maxScroll = 400;

  /// The matrix of a piece tipped back [degrees] on its base, in the
  /// perspective of `BookTokens.perspective` (negative X turns the top
  /// away from the eye; apply it with `Alignment.bottomCenter`).
  static Matrix4 leanMatrix(double degrees) => Matrix4.identity()
    ..setEntry(3, 2, 1 / BookTokens.perspective)
    ..rotateX(-degrees * math.pi / 180);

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

  /// The share of the page height the front layer may reach up to and still
  /// stand in front of the body. Above it (a wide or landscape page, where a
  /// strip's height grows with the width) the whole scene stays behind.
  static const double frontMaxReach = 0.2;

  /// How far up from the bottom of a [page] the front strips of [art] reach,
  /// from the strips' decoded [aspects] (height over width, in
  /// [layerImages] order), or null when one of them is not known (not
  /// decoded yet, let go before it decoded, or failed: then the whole scene
  /// stays behind, which looks the same).
  static double? frontReach(SceneArt art, Size page, List<double?>? aspects) {
    if (aspects == null) return null;
    var most = 0.0;
    for (var i = art.front; i < art.strips.length; i++) {
      final strip = art.strips[i];
      final aspect = i + 1 < aspects.length ? aspects[i + 1] : null;
      if (aspect == null) return null;
      final top = strip.y * page.height + aspect * strip.w * page.width;
      if (top > most) most = top;
    }
    return most;
  }

  /// True when the front of [art] reaches no higher than [frontMaxReach] of
  /// the [page], so it may stand in front of the body. False while the
  /// aspects are not known.
  static bool frontFits(SceneArt art, Size page, List<double?>? aspects) {
    final reach = frontReach(art, page, aspects);
    return reach != null && reach <= page.height * frontMaxReach;
  }

  /// Asset path of a scene picture.
  static String assetPath(String file) => '$sceneAssetFolder$file';

  /// The picture [file] of [art], not yet sized: an asset for a bundled
  /// scene, a file in the documents folder for a scene of the scene pack (a
  /// web address only in the web preview).
  static ImageProvider sceneImage(SceneArt art, String file) {
    final folder = art.folder;
    if (folder == null) return AssetImage(assetPath(file));
    if (folder.startsWith('http://') || folder.startsWith('https://')) {
      return NetworkImage('$folder$file');
    }
    return FileImage(File('$folder/$file'));
  }

  /// The width of the page the diorama fills: the width it is given, or the
  /// screen's when that is unbounded.
  static double pageWidth(BoxConstraints constraints, Size screen) =>
      constraints.hasBoundedWidth ? constraints.maxWidth : screen.width;

  /// The sky of [art] on a page [width] dp wide at pixel [ratio]. The sky is
  /// soft, so it is decoded at half the page's pixel width.
  static ImageProvider skyImage(SceneArt art, double width, double ratio) =>
      ResizeImage(sceneImage(art, art.sky), width: (width * ratio / 2).ceil());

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
      sceneImage(art, strip.file),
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
            final stack = Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                if (drawsSky)
                  Positioned.fill(
                    key: const ValueKey('diorama-sky'),
                    child: _layer(
                      context,
                      0,
                      skyImage(art, width, ratio),
                      BoxFit.cover,
                    ),
                  ),
                if (drawsOpenSky)
                  Positioned.fill(
                    key: const ValueKey('diorama-sky'),
                    child: _openSky(context, width, ratio, listenable),
                  ),
                for (var i = 0; i < art.strips.length; i++)
                  if (drawsStrip(i))
                    _strip(context, i, width, height, ratio, listenable),
              ],
            );
            final lip = layers == SceneLayers.front
                ? SceneFrontLip.maybeOf(context)
                : null;
            if (lip == null) return stack;
            return _lip(context, stack, lip, width);
          },
        ),
      ),
    );
  }

  /// [stack] cut to the bottom [lip] dp of the page: a paper foot (a solid
  /// page-paper rect, so no print or text shows through where a strip is
  /// see-through) with the strips on it, and a die-cut top (a hard clip, then
  /// a pencil line over a paper margin across the page), so no prop taller
  /// than the lip stands on the page body.
  Widget _lip(BuildContext context, Widget stack, double lip, double width) {
    final colors = context.appColors;
    return ClipRect(
      clipper: _LipClip(lip),
      child: CustomPaint(
        painter: _LipFootPainter(lip: lip, paper: colors.paper),
        foregroundPainter: _LipEdgePainter(
          lip: lip,
          paper: colors.card,
          line: colors.pencil,
        ),
        child: stack,
      ),
    );
  }

  /// [picture] of front strip [index], reporting its top to [frontExtent].
  Widget _reported(
    BuildContext context,
    int index,
    double bottom,
    Widget picture,
  ) {
    final extent = frontExtent;
    if (extent == null || layers != SceneLayers.front) return picture;
    return _ExtentReporter(
      extent: extent,
      index: index,
      bottom: bottom,
      cap: SceneFrontLip.maybeOf(context) ?? double.infinity,
      child: picture,
    );
  }

  Widget _strip(
    BuildContext context,
    int index,
    double width,
    double height,
    double ratio,
    ValueListenable<double>? listenable,
  ) {
    final strip = art.strips[index];
    final stripWidth = strip.w * width;
    if (layers.isBook) {
      return _bookStrip(context, index, width, height, ratio, listenable);
    }
    final picture = _layer(
      context,
      index + 1,
      stripImage(art, index, width, ratio),
      BoxFit.fitWidth,
    );
    final factor = parallaxFactor(art, index);
    return Positioned(
      key: ValueKey('diorama-strip-$index'),
      left: strip.x * width,
      bottom: strip.y * height,
      width: stripWidth,
      child: listenable == null || factor == 0
          ? _reported(context, index, strip.y * height, picture)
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

/// One strip of a book page's stage: a pop-up piece standing on the crease
/// (the box's bottom), with its flat shadow mask behind it (folding with
/// it), sliding at its depth's parallax and leaning back as the floor covers
/// the stage.
extension on SceneDiorama {
  Widget _openSky(
    BuildContext context,
    double width,
    double ratio,
    ValueListenable<double>? listenable,
  ) {
    final piece = StandUp(
      depth: BookDepth.wall,
      shadow: const PaperShadow.none(),
      child: _Picture(
        image: SceneDiorama.skyImage(art, width, ratio),
        fit: BoxFit.cover,
      ),
    );
    if (listenable == null) return piece;
    return ValueListenableBuilder<double>(
      valueListenable: listenable,
      child: piece,
      builder: (context, offset, child) => Transform.translate(
        offset: Offset(
          0,
          -SceneDiorama.clampScroll(offset) * BookTokens.parallaxWall,
        ),
        child: child,
      ),
    );
  }

  Widget _bookStrip(
    BuildContext context,
    int index,
    double width,
    double height,
    double ratio,
    ValueListenable<double>? listenable,
  ) {
    final strip = art.strips[index];
    final depth = index == 0 ? BookDepth.far : BookDepth.mid;
    final shadowFile = strip.shadow;
    final Widget piece = StandUp(
      depth: depth,
      // The baked mask folds with its strip; one step, as the masks are
      // composed (`popup_edges.py`).
      shadow: shadowFile == null
          ? const PaperShadow.none()
          : PaperShadow.mask(
              ResizeImage(
                SceneDiorama.sceneImage(art, shadowFile),
                width: (strip.w * width * ratio / 2).ceil(),
              ),
              steps: 1,
            ),
      child: _Picture(
        image: SceneDiorama.stripImage(art, index, width, ratio),
        fit: BoxFit.fitWidth,
      ),
    );
    return Positioned(
      key: ValueKey('diorama-strip-$index'),
      left: strip.x * width,
      bottom: strip.y * height,
      width: strip.w * width,
      child: listenable == null
          ? piece
          : _BookStripScroll(
              scroll: listenable,
              factor: depth.parallax,
              child: piece,
            ),
    );
  }
}

/// Slides a book strip up by [factor] of the clamped scroll and tips it back
/// on its base up to
/// `BookTokens.leanDegrees` as the floor comes up over the stage. Only the
/// transform changes; the strip is not rebuilt.
class _BookStripScroll extends StatelessWidget {
  const _BookStripScroll({
    required this.scroll,
    required this.factor,
    required this.child,
  });

  final ValueListenable<double> scroll;
  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: scroll,
    child: child,
    builder: (context, offset, child) {
      final at = SceneDiorama.clampScroll(offset);
      // Always the same Transform (the identity at 0), so the strip under it
      // is never torn down when the scroll leaves or comes back to the top.
      if (at == 0) {
        return Transform(transform: Matrix4.identity(), child: child);
      }
      // Tipped back (negative X, see `applyPerspective`) as the floor rises.
      final degrees = BookTokens.leanDegrees * at / SceneDiorama.maxScroll;
      return Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.translationValues(0, -at * factor, 0)
          ..multiply(SceneDiorama.leanMatrix(degrees)),
        child: child,
      );
    },
  );
}

/// How far up from the page bottom the front strips of a scene reach, in
/// logical pixels, as they are laid out: the room a list under the front
/// must leave (`SceneFront.insetOf`). 0 while no front is drawn. The page
/// that places a `SceneFront` owns it.
class SceneFrontExtent extends ValueNotifier<double> {
  SceneFrontExtent() : super(0);

  final Map<int, double> _tops = {};
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Strip [index] reaches [top] above the page bottom. Called after layout,
  /// never during a build. A report after the page has gone is dropped.
  void report(int index, double top) {
    if (_disposed) return;
    _tops[index] = top;
    var most = 0.0;
    for (final t in _tops.values) {
      if (t > most) most = t;
    }
    value = most;
  }

  /// Strip [index] is no longer drawn.
  void forget(int index) {
    if (_disposed || _tops.remove(index) == null) return;
    var most = 0.0;
    for (final t in _tops.values) {
      if (t > most) most = t;
    }
    value = most;
  }
}

/// Tells a front-layer [SceneDiorama] below it to draw only a low lip of
/// [height] dp at the page bottom (`SceneFront.lip`): the bottom [height] dp
/// of the front strips, cut hard, with a die-cut top line. Without one the
/// front draws whole.
class SceneFrontLip extends InheritedWidget {
  const SceneFrontLip({super.key, required this.height, required super.child});

  final double height;

  /// The lip height above [context], or null for a whole front.
  static double? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SceneFrontLip>()?.height;

  @override
  bool updateShouldNotify(SceneFrontLip oldWidget) =>
      height != oldWidget.height;
}

/// Clips to the bottom [lip] dp of the box: a hard edge, no anti-aliasing.
class _LipClip extends CustomClipper<Rect> {
  const _LipClip(this.lip);

  final double lip;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    0,
    math.max(0.0, size.height - lip),
    size.width,
    size.height,
  );

  @override
  bool shouldReclip(_LipClip oldClipper) => oldClipper.lip != lip;
}

/// The paper foot of a lip: one flat rect of page paper under the strips.
class _LipFootPainter extends CustomPainter {
  _LipFootPainter({required this.lip, required this.paper});

  final double lip;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final top = math.max(0.0, size.height - lip);
    canvas.drawRect(
      Rect.fromLTRB(0, top, size.width, size.height),
      Paint()..color = paper,
    );
  }

  @override
  bool shouldRepaint(_LipFootPainter old) =>
      old.lip != lip || old.paper != paper;
}

/// The die-cut top of a lip: across the page a pencil line on the top edge
/// and a paper margin of `BookTokens.dieCutMargin` under it, two flat rects.
class _LipEdgePainter extends CustomPainter {
  _LipEdgePainter({required this.lip, required this.paper, required this.line});

  final double lip;
  final Color paper;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final top = math.max(0.0, size.height - lip);
    const stroke = BookTokens.sheetEdgeLine;
    canvas
      ..drawRect(
        Rect.fromLTRB(0, top, size.width, top + stroke),
        Paint()..color = line,
      )
      ..drawRect(
        Rect.fromLTRB(
          0,
          top + stroke,
          size.width,
          top + stroke + BookTokens.dieCutMargin,
        ),
        Paint()..color = paper,
      );
  }

  @override
  bool shouldRepaint(_LipEdgePainter old) =>
      old.lip != lip || old.paper != paper || old.line != line;
}

/// Reports the laid-out height of its child, plus [bottom], to [extent]
/// after the frame, when it changes.
class _ExtentReporter extends SingleChildRenderObjectWidget {
  const _ExtentReporter({
    required this.extent,
    required this.index,
    required this.bottom,
    required this.cap,
    required super.child,
  });

  final SceneFrontExtent extent;
  final int index;
  final double bottom;

  /// The height of the lip the strip is cut to, or infinity for a whole front.
  final double cap;

  @override
  _RenderExtentReporter createRenderObject(BuildContext context) =>
      _RenderExtentReporter(extent, index, bottom, cap);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderExtentReporter renderObject,
  ) => renderObject
    ..extent = extent
    ..index = index
    ..bottom = bottom
    ..cap = cap;
}

class _RenderExtentReporter extends RenderProxyBox {
  _RenderExtentReporter(this.extent, this.index, this.bottom, this.cap);

  SceneFrontExtent extent;
  int index;
  double bottom;
  double cap;
  double? _sent;

  @override
  void performLayout() {
    super.performLayout();
    // A lip is drawn at its full height, whatever the strip's own.
    final top = cap.isFinite ? cap : bottom + size.height;
    if (top == _sent) return;
    _sent = top;
    // Not during layout: the inset rebuilds the lists in the next frame.
    // Layout runs inside a frame, so this callback runs at its end.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) extent.report(index, top);
    });
  }

  @override
  void detach() {
    super.detach();
    _sent = null;
    final (extent, index) = (this.extent, this.index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!attached) extent.forget(index);
    });
  }
}

/// One scene picture on its own repaint boundary, decoded at the size its
/// [image] asks for. A picture that is missing or fails to decode draws
/// nothing.
class _Picture extends StatelessWidget {
  const _Picture({required this.image, required this.fit, this.opacity});

  final ImageProvider image;
  final BoxFit fit;

  /// The paint alpha while the scene stands up, or null for full.
  final Animation<double>? opacity;

  @override
  Widget build(BuildContext context) {
    final colors = context.pencil.colors;
    final wash = context.pencil.clear.sceneWash;
    return RepaintBoundary(
      child: Image(
        image: image,
        // The clear look: a calmer scene, washed towards the paper on the
        // image paint itself (no layer).
        color: wash == 0 ? null : colors.paper.withValues(alpha: wash),
        colorBlendMode: BlendMode.srcATop,
        fit: fit,
        opacity: opacity,
        alignment: Alignment.bottomCenter,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
      ),
    );
  }
}

/// A strip standing up: the pop-up rise of [PopUpPose] (from the fold,
/// scale from 0.9, leaning back to upright) at full opacity, so the box adds
/// no opacity layer. The strip fades with its own paint alpha instead.
class RisePose extends PopUpPose {
  const RisePose(super.timing);

  @override
  double opacityAt(double t) => 1;
}
