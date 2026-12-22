import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../data/scene_art_source.dart';
import '../../data/scene_pack_library.dart';
import '../../logic/scene_pick.dart';
import '../../models/app_settings.dart';
import '../../models/scene_art.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../pencil/pencil_painters.dart' show PaperPainter;
import '../scene_scope.dart';
import 'scene_diorama.dart';
import 'scene_front.dart';
import 'scene_precache.dart';

/// The scene of this session behind a page: the day or the evening version of
/// the scene [SceneScope] picks, on plain paper. While the art loads, or when
/// the scene has none, only the paper shows; the sky and the strips then
/// arrive together ([SceneWhenReady]). It fills its parent and takes no
/// taps.
///
/// It listens to the collection store but rebuilds only when the scenery, the
/// style or the unlocked scenes change, not on every mark. It also picks again
/// when the scene pack comes or goes ([ScenePackLibrary]): a pack scene that
/// is gone gives way to the random pick.
///
/// With [wash] above 0 a flat paper wash lies over the scene: the paper at
/// that alpha in one rect, plus the faint grain (no Opacity, no layer). It
/// is there while the art loads too, so the page never flashes.
///
/// [layers] splits the scene for a page with a front layer: `back` here
/// behind the body, `front` in a [SceneFront] above it. The front part has
/// no paper and no wash: it is only the front strips on a see-through box.
class SceneBackdrop extends StatefulWidget {
  const SceneBackdrop({
    super.key,
    this.scroll,
    this.wash = 0,
    this.layers = SceneLayers.all,
    this.frontExtent,
  });

  /// Passed on to [SceneDiorama.frontExtent] (a [SceneFront]).
  final SceneFrontExtent? frontExtent;

  /// Which layers of the scene to draw.
  final SceneLayers layers;

  /// The scroll offset of the page's list, passed on to [SceneDiorama].
  final ValueListenable<double>? scroll;

  /// Alpha of the paper wash over the scene, 0 for none.
  final double wash;

  /// True when [context] has what the backdrop needs (the collection and the
  /// scene session). Without them a page shows plain paper instead.
  static bool canShow(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SceneScope>() != null &&
      context.getInheritedWidgetOfExactType<CollectionScope>() != null;

  @override
  State<SceneBackdrop> createState() => _SceneBackdropState();
}

class _SceneBackdropState extends State<SceneBackdrop> {
  Future<Map<String, SceneArtSet>>? _library;
  AssetBundle? _bundle;
  CollectionStore? _store;
  SceneSession? _session;
  AppSettings? _seen;
  late String _id;

  @override
  void initState() {
    super.initState();
    ScenePackLibrary.installed.addListener(_onPack);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (loadedSceneArt(bundle) == null) {
      // Until the list is there, run again when the page is come back to (its
      // tickers go on again): a list that failed to load is then read anew.
      TickerMode.valuesOf(context);
      _library = loadSceneArt(bundle);
    } else if (!identical(bundle, _bundle)) {
      _library = loadSceneArt(bundle);
    }
    _bundle = bundle;
    // `storeOf` and `SceneScope.of` do not subscribe this widget: the store
    // is listened to below, and only a change of scene rebuilds.
    final store = CollectionScope.storeOf(context);
    if (!identical(store, _store)) {
      _store?.removeListener(_onStore);
      _store = store;
      store.addListener(_onStore);
    }
    _session = SceneScope.of(context);
    _seen = null;
    _id = _pick(store.value.settings);
  }

  String _pick(AppSettings settings) {
    _seen = settings;
    return _session!.current(settings).id;
  }

  void _onStore() {
    final settings = _store!.value.settings;
    final seen = _seen;
    if (seen != null &&
        seen.scenery == settings.scenery &&
        seen.sceneStyle == settings.sceneStyle &&
        listEquals(seen.unlockedScenes, settings.unlockedScenes)) {
      return;
    }
    final id = _pick(settings);
    if (id != _id) setState(() => _id = id);
  }

  /// The pack came or went: the scene may have changed, and its art (or a
  /// pack scene's art) may now be there or gone.
  void _onPack() {
    final store = _store;
    if (store == null) return;
    setState(() => _id = _pick(store.value.settings));
  }

  @override
  void dispose() {
    ScenePackLibrary.installed.removeListener(_onPack);
    _store?.removeListener(_onStore);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = _id;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = context.appColors;
    final scene = FutureBuilder<Map<String, SceneArtSet>>(
      future: _library,
      // Loaded already: the scene shows in the first frame, not bare paper.
      initialData: loadedSceneArt(_bundle!),
      builder: (context, snapshot) {
        final set = sceneArtOf(snapshot.data, id);
        if (set == null) return const SizedBox.expand();
        // The sky and the strips together, once all have decoded.
        return SceneWhenReady(
          art: set.forBrightness(dark: dark),
          scroll: widget.scroll,
          layers: widget.layers,
          frontExtent: widget.frontExtent,
        );
      },
    );
    // The parts drawn over something else have no paper of their own.
    if (widget.layers == SceneLayers.front ||
        widget.layers == SceneLayers.strips ||
        widget.layers == SceneLayers.allStrips) {
      return IgnorePointer(child: scene);
    }
    return IgnorePointer(
      child: ColoredBox(
        color: colors.paper,
        child: widget.wash <= 0
            ? scene
            : CustomPaint(
                foregroundPainter: PaperPainter(
                  context.pencil,
                  wash: widget.wash,
                ),
                child: scene,
              ),
      ),
    );
  }
}
