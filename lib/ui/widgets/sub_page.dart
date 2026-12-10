import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../book/book.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../scene/scene_backdrop.dart';
import '../scene/scene_diorama.dart';
import '../scene/scene_front.dart';
import '../scene_scope.dart';

/// What stands behind a [SubPage] (art pass, finding 1).
enum SubPageBackdrop {
  /// The session's scene, as on Home: a diorama page (Mug, Overview). Text
  /// must sit on kit cards, notes or tags. With [SubPage.front] the scene's
  /// front layer stands in front of the body ([SceneFront]).
  scene,

  /// The session's scene under a flat paper wash
  /// ([PencilTokens.sceneWash]): the note pad over the inside cover
  /// (Settings, Scenery, Say thanks, About, My photo).
  washedScene,

  /// Plain paper with the faint grain, no scene.
  paper,
}

/// The old form of [SubPage], kept for Mug detail, Overview and My photo until
/// package D moves them to a `BookPage`, then it goes with the wash token.
/// A screen with a pencil sticker back button and a hanging sign title:
/// everything but Home. The session's scene (the one Home shows) stands
/// behind it, washed or not as [backdrop] says; the body sits under the
/// sign. The title wraps at word breaks, so a long one or a large text size
/// grows the sign and never clips it.
///
/// Without a scene session above it (a widget test) the page is plain paper.
class _LegacySubPage extends StatefulWidget {
  const _LegacySubPage({
    required this.title,
    required this.body,
    this.backdrop = SubPageBackdrop.washedScene,
    this.front = false,
  });

  /// On a [SubPageBackdrop.scene] page: draw the scene's front layer in
  /// front of [body] (owner decision Q). The body must then leave
  /// [SceneFront.insetOf] at the foot of its list, so at rest no text or tap
  /// target sits under the front. Ignored on the other backdrops: the washed
  /// inside cover keeps the whole scene under its wash.
  final bool front;

  final String title;
  final Widget body;

  /// What stands behind the page. The washed scene unless the page is a
  /// diorama page.
  final SubPageBackdrop backdrop;

  /// The room the back button takes on the left, and the same on the right so
  /// the sign stays centred.
  static const double _side = AppSizes.tap + AppSpacing.sm;

  /// The sub-page sign is the small one: the smallest size that still has the
  /// word-by-word tilt, on a short string, so it takes about 68 dp, not 88.
  static const double _signSize = PencilTokens.handJitterFrom;
  static const double _signString = 12;

  @override
  State<_LegacySubPage> createState() => _LegacySubPageState();
}

class _LegacySubPageState extends State<_LegacySubPage> {
  /// How far up the front reaches, measured by the [SceneFront].
  final SceneFrontExtent _extent = SceneFrontExtent();

  @override
  void dispose() {
    _extent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _LegacySubPage(:title, :body, :backdrop) = widget;
    const side = _LegacySubPage._side;
    final page = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  AppSpacing.s,
                  0,
                  0,
                ),
                child: Tooltip(
                  message: Strings.back,
                  excludeFromSemantics: true,
                  child: PencilStickerButton(
                    glyph: PencilGlyph.back,
                    label: Strings.back,
                    onPressed: () => AppRoutes.back(context),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: PencilSignTitle(
                    title,
                    size: _LegacySubPage._signSize,
                    stringLength: _LegacySubPage._signString,
                  ),
                ),
              ),
              const SizedBox(width: side),
            ],
          ),
          Expanded(child: body),
        ],
      ),
    );
    if (backdrop == SubPageBackdrop.paper || !SceneBackdrop.canShow(context)) {
      return Scaffold(body: PaperPage(child: page));
    }
    // The scene is the page, as on Home. It stands still where Home's scene
    // stood when this page opened, so the fade or turn between the two shows
    // the strips in one place, with no jump when the page lands or leaves.
    // A diorama page that asks for it stands the scene's front layer in
    // front of the body (owner decision Q), unless the front would reach
    // above `SceneDiorama.frontMaxReach` of the page (wide, landscape): then
    // the whole scene stays behind and the lists get no inset.
    final palette = context.appColors;
    final at = AlwaysStoppedAnimation(SceneScope.of(context).scroll);
    final front = widget.front && backdrop == SubPageBackdrop.scene;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: SceneBackdrop(
            scroll: at,
            wash: backdrop == SubPageBackdrop.washedScene
                ? PencilTokens.sceneWash
                : 0,
            layers: front ? SceneLayers.back : SceneLayers.all,
          ),
        ),
        Scaffold(
          backgroundColor: palette.paper.withValues(alpha: 0),
          body: front
              // Its own Builder: a keyboard frame rebuilds only the inset
              // and the lists that read it, not the scene.
              ? Builder(
                  builder: (context) => SceneFrontInset(
                    extent: _extent,
                    // The body ends at the safe area (or above the keyboard,
                    // which hides the front), the front at the page bottom.
                    below: math.max(
                      MediaQuery.paddingOf(context).bottom,
                      MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: page,
                  ),
                )
              : page,
        ),
        if (front) Positioned.fill(child: SceneFront(extent: _extent)),
      ],
    );
  }
}

/// A page of the book for everything but Home and its three tabs: a thin
/// wrapper on a [BookPage] (low crease, endpaper print) with the dog-ear
/// [DogEarBack] and the title on the sign in its header.
///
/// Give it the floor as [slivers] (`SubPage.slivers`): the page applies the
/// side margins, scrolls them, and pads the end of the floor itself, so
/// they add no bottom padding. Lists inside use `SliverList.builder`.
///
/// Without a scene session above it (a widget test) the wall is a flat panel.
class SubPage extends StatelessWidget {
  /// The floor as slivers: the form every package E screen uses.
  const SubPage.slivers({
    super.key,
    required this.title,
    required List<Widget> this.slivers,
    this.crease = BookCrease.low,
    this.print = BookPrint.endpaper,
    this.wallProps = const [],
    this.gagSpots = const [],
    this.front = false,
  }) : body = null,
       backdrop = SubPageBackdrop.scene;

  /// The old form: a box [body] that scrolls itself, on the old scene page
  /// ([_LegacySubPage]). Transitional, for Mug detail, Overview and My photo
  /// until package D moves them to a `BookPage`; then it goes.
  const SubPage({
    super.key,
    required this.title,
    required Widget this.body,
    this.backdrop = SubPageBackdrop.washedScene,
    this.front = false,
  }) : slivers = null,
       crease = BookCrease.low,
       print = BookPrint.endpaper,
       wallProps = const [],
       gagSpots = const [];

  final String title;

  /// The floor content, or null for the old [body] form.
  final List<Widget>? slivers;
  final Widget? body;
  final SubPageBackdrop backdrop;

  final BookCrease crease;
  final BookPrint print;

  /// Stand-ups on the stage behind the floor ([BookPage.wallProps]).
  final List<Widget> wallProps;

  /// Where a critter may land ([BookPage.gagSpots]).
  final List<BookGagSpot> gagSpots;

  /// Draw the scene's front layer in front of the floor. Off by default on
  /// sub-pages: their text scrolls, and grass drawn over it cuts the line.
  final bool front;

  /// The room the floor leaves at its sides: the gutter and the page stack
  /// edge, plus a margin.
  static EdgeInsets margin() => EdgeInsets.fromLTRB(
    BookGutter.width + AppSpacing.m,
    AppSpacing.s,
    BookTokens.stackEdge + AppSpacing.m,
    0,
  );

  @override
  Widget build(BuildContext context) {
    final floor = slivers;
    if (floor == null) {
      return _LegacySubPage(
        title: title,
        body: body!,
        backdrop: backdrop,
        front: front,
      );
    }
    return BookPage(
      pageKey: 'sub:$title',
      crease: crease,
      print: print,
      front: front,
      wallProps: wallProps,
      gagSpots: gagSpots,
      header: BookHeader(title: title, back: true),
      slivers: [
        SliverPadding(
          padding: margin(),
          sliver: SliverMainAxisGroup(slivers: floor),
        ),
      ],
    );
  }
}
