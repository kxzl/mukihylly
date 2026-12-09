import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../data/scene_art_source.dart';
import '../../logic/scene_pick.dart';
import '../../models/app_settings.dart';
import '../../models/scene_art.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../pencil/pencil_painters.dart' show PaperPainter;
import '../scene_scope.dart';
import 'scene_diorama.dart';

/// The scene of this session behind a page: the day or the evening version of
/// the scene [SceneScope] picks, on plain paper. While the art loads, or when
/// the scene has none, only the paper shows. It fills its parent and takes no
/// taps.
///
/// It listens to the collection store but rebuilds only when the scenery, the
/// style or the unlocked scenes change, not on every mark.
///
/// With [wash] above 0 a flat paper wash lies over the scene: the paper at
/// that alpha in one rect, plus the faint grain (no Opacity, no layer). It
/// is there while the art loads too, so the page never flashes.
class SceneBackdrop extends StatefulWidget {
  const SceneBackdrop({super.key, this.scroll, this.wash = 0});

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
  /// The scene list once it has loaded, per bundle: a page pushed later
  /// draws its scene in its first frame, not one frame of bare paper.
  static final Expando<Map<String, SceneArtSet>> _ready = Expando();

  Future<Map<String, SceneArtSet>>? _library;
  AssetBundle? _bundle;
  CollectionStore? _store;
  SceneSession? _session;
  AppSettings? _seen;
  late String _id;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (!identical(bundle, _bundle)) {
      _bundle = bundle;
      _library = loadSceneArt(bundle)..then((m) => _ready[bundle] = m);
    }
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

  @override
  void dispose() {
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
      initialData: _ready[_bundle!],
      builder: (context, snapshot) {
        final set = snapshot.data?[id];
        if (set == null) return const SizedBox.expand();
        return SceneDiorama(
          art: set.forBrightness(dark: dark),
          scroll: widget.scroll,
        );
      },
    );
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
