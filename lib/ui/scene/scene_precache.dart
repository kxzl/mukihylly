import 'dart:async';
import 'dart:collection';
import 'dart:math';
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/scene_art_source.dart';
import '../../logic/scene_pick.dart';
import '../../models/app_settings.dart';
import '../../models/scene_art.dart';
import '../../theme/app_motion.dart';
import 'scene_diorama.dart';

/// Decodes every layer of a scene before any of them is drawn (art pass 2,
/// finding 15).
///
/// Each layer is its own picture with its own decode. Drawn one by one, the
/// strips (small files) arrived first and the tall sky last, so a slow phone
/// or a busy start showed the strips on bare paper. Here the sky and the
/// strips of one scene are one unit: [warm] starts all the decodes and
/// completes when the last one is done (or failed), and [SceneWhenReady]
/// draws the scene only then. A picture that fails counts as done: it draws
/// nothing, as before.
///
/// A warmed scene keeps a listener on each of its pictures, so the image
/// cache holds them while the scene is not on screen yet. Only the last
/// [keep] scenes are held.
abstract final class ScenePrecache {
  static final LinkedHashMap<_Key, _Warm> _warm = LinkedHashMap();

  /// How many warmed scenes stay held (the day and the night version).
  static const int keep = 2;

  static _Key _key(
    SceneArt art,
    double width,
    double ratio,
    AssetBundle? bundle,
  ) => (
    [
      ?art.folder,
      art.sky,
      for (final strip in art.strips) strip.file,
    ].join('|'),
    width,
    ratio,
    bundle ?? rootBundle,
  );

  /// Starts decoding every layer of [art] as [SceneDiorama] draws it on a
  /// page [width] dp wide at pixel [ratio], and completes when all of them
  /// are done. Calling it again for the same scene and size gives the same
  /// future and starts nothing.
  static Future<void> warm(
    SceneArt art, {
    required double width,
    required double ratio,
    AssetBundle? bundle,
  }) {
    final key = _key(art, width, ratio, bundle);
    final hit = _warm.remove(key);
    if (hit != null) {
      _warm[key] = hit;
      return hit.done.future;
    }
    final entry = _Warm(
      SceneDiorama.layerImages(art, width, ratio),
      ImageConfiguration(
        bundle: bundle,
        devicePixelRatio: ratio,
        platform: defaultTargetPlatform,
      ),
    );
    _warm[key] = entry;
    while (_warm.length > keep) {
      _warm.remove(_warm.keys.first)!.release();
    }
    return entry.done.future;
  }

  /// True when every layer of [art] at this size has decoded (or failed),
  /// so the scene can be drawn whole in this frame.
  static bool isReady(
    SceneArt art, {
    required double width,
    required double ratio,
    AssetBundle? bundle,
  }) => _warm[_key(art, width, ratio, bundle)]?.done.isCompleted ?? false;

  /// Height over width of each layer of [art] as decoded at this size (the
  /// sky first, then the strips), once every layer is done; null before.
  /// A layer that failed is null in the list.
  static List<double?>? aspectsOf(
    SceneArt art, {
    required double width,
    required double ratio,
    AssetBundle? bundle,
  }) {
    final entry = _warm[_key(art, width, ratio, bundle)];
    return entry != null && entry.done.isCompleted ? entry.aspects : null;
  }

  /// Lets go of every warmed scene (tests).
  @visibleForTesting
  static void clear() {
    for (final entry in _warm.values) {
      entry.release();
    }
    _warm.clear();
  }

  /// How long the start-up may hold the first frame (the native splash
  /// stays) while the scene Home opens on decodes: zero, Home's first frame
  /// shows paper and the whole scene lands a moment later. Above zero, see
  /// [holdFirstFrame].
  static const Duration startHold = Duration.zero;

  /// Warms the scene the app will open on, from before the first frame: the
  /// scene list is read and the layers start decoding while the app builds.
  ///
  /// [random] must give the same numbers as the one the app's [SceneSession]
  /// gets (`MukihyllyApp.random`, made from the same seed), so a "change
  /// each time" pick here is the pick Home makes. The view size is read
  /// after the scene list has loaded, so metrics that arrive after `main`
  /// starts still count. A view with no size by then warms nothing; Home
  /// then warms the scene itself.
  static Future<void> warmStart({
    required AppSettings settings,
    required Random random,
    required FlutterView view,
    AssetBundle? bundle,
  }) async {
    final id = SceneSession(random: random).current(settings).id;
    final library = await loadSceneArt(bundle ?? rootBundle);
    final set = sceneArtOf(library, id);
    if (set == null) return;
    final ratio = view.devicePixelRatio;
    if (view.physicalSize.isEmpty || ratio <= 0) return;
    // The page width as the layout computes it: physical size over ratio.
    final width = view.physicalSize.width / ratio;
    final dark = switch (settings.theme) {
      ThemeSetting.dark => true,
      ThemeSetting.light => false,
      ThemeSetting.system =>
        view.platformDispatcher.platformBrightness == Brightness.dark,
    };
    await warm(
      set.forBrightness(dark: dark),
      width: width,
      ratio: ratio,
      bundle: bundle,
    );
  }

  /// Holds the first frame until [warm] is done or [cap] has passed,
  /// whichever comes first: [defer] runs at once (call this before
  /// `runApp`), [allow] runs exactly once after. A warm-up that fails or
  /// hangs costs at most [cap].
  static Future<void> holdFirstFrame(
    Future<void> warm, {
    required Duration cap,
    required VoidCallback defer,
    required VoidCallback allow,
  }) async {
    defer();
    try {
      await Future.any([
        warm.catchError((Object _) {}),
        Future<void>.delayed(cap),
      ]);
    } finally {
      allow();
    }
  }
}

typedef _Key = (String, double, double, AssetBundle);

/// The decodes of one scene at one size.
class _Warm {
  _Warm(List<ImageProvider> images, ImageConfiguration configuration)
    : aspects = List<double?>.filled(images.length, null) {
    var left = images.length;
    for (final (index, image) in images.indexed) {
      var counted = false;
      void one() {
        if (counted) return;
        counted = true;
        left--;
        if (left == 0 && !done.isCompleted) done.complete();
      }

      final stream = image.resolve(configuration);
      final listener = ImageStreamListener((info, _) {
        final picture = info.image;
        if (picture.width > 0) aspects[index] = picture.height / picture.width;
        // Each listener gets its own handle of the picture: let go of it
        // (the cache keeps the picture while the listener is on).
        info.dispose();
        one();
      }, onError: (_, _) => one());
      _held.add((stream, listener));
      stream.addListener(listener);
    }
    if (images.isEmpty) done.complete();
  }

  final Completer<void> done = Completer<void>();
  final List<(ImageStream, ImageStreamListener)> _held = [];

  /// Height over width of each decoded picture, in [SceneDiorama.layerImages]
  /// order (the sky first), or null for one that failed or never decoded.
  final List<double?> aspects;

  /// Takes the listeners off. A warm-up still decoding counts as done, so
  /// nothing waits on it for ever (a waiting [SceneWhenReady] builds again
  /// and warms its scene anew).
  void release() {
    for (final (stream, listener) in _held) {
      stream.removeListener(listener);
    }
    _held.clear();
    if (!done.isCompleted) done.complete();
  }
}

/// The scene [art] as a [SceneDiorama], drawn only when all its layers have
/// decoded ([ScenePrecache]): the sky and the strips arrive in one frame,
/// never the strips on bare paper. Until then it draws the scene it drew
/// before (a theme or scenery change swaps the whole scene at once), or
/// nothing on the first load, so the paper behind shows. A scene that is
/// warm already draws in the first frame, at rest.
///
/// When the first scene becomes ready after the page is up (a cold start),
/// it does not pop in: it stands up as a pop-up page at that moment
/// ([SceneDiorama.standUp], under `AppMotion.popSettle`). Under reduced
/// motion it just appears.
class SceneWhenReady extends StatefulWidget {
  const SceneWhenReady({
    super.key,
    required this.art,
    this.scroll,
    this.layers = SceneLayers.all,
    this.frontExtent,
    this.wholeIfTall = true,
  });

  /// Whether a part without the front strips draws them after all when they
  /// are too tall to stand in front of the page. Off on a wide stage: the
  /// front strip, as wide as the page, would hide the rest of the scene.
  final bool wholeIfTall;

  /// Passed on to [SceneDiorama.frontExtent].
  final SceneFrontExtent? frontExtent;

  /// Which layers to draw, passed on to [SceneDiorama]. The whole scene is
  /// warmed whichever part is drawn, so a back and a front part of one
  /// scene become ready in the same frame and stand up together.
  final SceneLayers layers;

  /// The layers to draw.
  final SceneArt art;

  /// Passed on to [SceneDiorama].
  final ValueListenable<double>? scroll;

  @override
  State<SceneWhenReady> createState() => _SceneWhenReadyState();
}

class _SceneWhenReadyState extends State<SceneWhenReady>
    with SingleTickerProviderStateMixin {
  /// The stand-up of a scene that became ready after the first frame, while
  /// it plays. Dropped when done, so the scene is plain pictures again.
  AnimationController? _standUp;

  /// The scene [_standUp] stands up.
  SceneArt? _standingArt;

  /// True once a scene has been drawn (or was ready in the first build):
  /// later scenes swap without a stand-up.
  bool _stood = false;

  @override
  void dispose() {
    _standUp?.dispose();
    super.dispose();
  }

  /// The first scene is ready now, after the page was up: stand it up.
  void _arrived() {
    _stood = true;
    final motion = AppMotion.of(context);
    if (motion.reduced) return;
    _standingArt = widget.art;
    final controller = _standUp = AnimationController(
      vsync: this,
      duration: SceneDiorama.standUpDuration(widget.art, motion),
    );
    controller.addStatusListener((status) {
      if (status != AnimationStatus.completed || !mounted) return;
      // The pictures are in the image cache: the plain ones draw at once.
      // The controller goes after that frame, once nothing listens to it.
      setState(() => _standUp = null);
      WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    });
    controller.forward();
  }

  /// The scene drawn now: [SceneWhenReady.art] once it is ready.
  SceneArt? _shown;

  /// The layer aspects of [_shown] (`ScenePrecache.aspectsOf`): they do not
  /// change with the page size, so a resize keeps them while it re-warms.
  List<double?>? _aspects;

  /// The scene and size being warmed.
  Object? _waiting;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final bundle = DefaultAssetBundle.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final art = widget.art;
        final width = SceneDiorama.pageWidth(constraints, screen);
        // Starts the decodes, or finds them started (or done) already.
        final warm = ScenePrecache.warm(
          art,
          width: width,
          ratio: ratio,
          bundle: bundle,
        );
        if (ScenePrecache.isReady(
          art,
          width: width,
          ratio: ratio,
          bundle: bundle,
        )) {
          if (!identical(_shown, art) || _aspects == null) {
            _aspects = ScenePrecache.aspectsOf(
              art,
              width: width,
              ratio: ratio,
              bundle: bundle,
            );
          }
          _shown = art;
          _waiting = null;
          _stood = true;
        } else {
          final waiting = (art, width, ratio);
          if (waiting != _waiting) {
            _waiting = waiting;
            warm.then((_) {
              if (!mounted || _waiting != waiting) return;
              // Forget the key: if this entry was evicted, the build that
              // follows must listen to the fresh entry for the same key.
              _waiting = null;
              setState(() {
                if (!_stood) _arrived();
              });
            });
          }
        }
        final shown = _shown;
        if (shown == null) return const SizedBox.expand();
        // A front that would reach too far up (a wide or landscape page)
        // stays behind the page: the back part draws the whole scene, the
        // front part nothing, so no list gets an inset.
        var layers = widget.layers;
        if (layers != SceneLayers.all &&
            layers != SceneLayers.wall &&
            layers != SceneLayers.allStrips) {
          final page = Size(
            width,
            constraints.hasBoundedHeight
                ? constraints.maxHeight
                : screen.height,
          );
          if (!SceneDiorama.frontFits(shown, page, _aspects)) {
            if (layers == SceneLayers.front) return const SizedBox.expand();
            if (widget.wholeIfTall) {
              layers = layers == SceneLayers.strips
                  ? SceneLayers.allStrips
                  : SceneLayers.all;
            }
          }
        }
        return SceneDiorama(
          art: shown,
          scroll: widget.scroll,
          layers: layers,
          frontExtent: widget.frontExtent,
          // Only the scene that arrived stands up: a swap that lands while
          // it plays draws at rest.
          // A book page stands its strips up itself (`StandUp`).
          standUp: identical(shown, _standingArt) && !layers.isBook
              ? _standUp
              : null,
        );
      },
    );
  }
}
