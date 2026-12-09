import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/scene_art_source.dart';
import '../../models/scene_art.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../scene_scope.dart';
import 'scene_diorama.dart';

/// The scene of this session behind a page: the day or the evening version of
/// the scene [SceneScope] picks, on plain paper. While the art loads, or when
/// the scene has none, only the paper shows. It fills its parent and takes no
/// taps.
class SceneBackdrop extends StatefulWidget {
  const SceneBackdrop({super.key, this.scroll});

  /// The scroll offset of the page's list, passed on to [SceneDiorama].
  final ValueListenable<double>? scroll;

  @override
  State<SceneBackdrop> createState() => _SceneBackdropState();
}

class _SceneBackdropState extends State<SceneBackdrop> {
  Future<Map<String, SceneArtSet>>? _library;
  AssetBundle? _bundle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (!identical(bundle, _bundle)) {
      _bundle = bundle;
      _library = loadSceneArt(bundle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    final id = SceneScope.of(context).current(settings).id;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = context.appColors;
    return IgnorePointer(
      child: ColoredBox(
        color: colors.paper,
        child: FutureBuilder<Map<String, SceneArtSet>>(
          future: _library,
          builder: (context, snapshot) {
            final set = snapshot.data?[id];
            if (set == null) return const SizedBox.expand();
            return SceneDiorama(
              art: set.forBrightness(dark: dark),
              scroll: widget.scroll,
            );
          },
        ),
      ),
    );
  }
}
