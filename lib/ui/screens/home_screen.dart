// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../../models/app_settings.dart';
import '../collection_scope.dart';
import '../routes.dart';
import '../scene/scene_scroll_host.dart';
import '../widgets/treat_message.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../widgets/sticker_button.dart';
import 'missing/missing_body.dart';
import 'shelf/shelf_view.dart';

/// The two pages of the home screen.
enum HomeTab { shelf, missing }

/// Home with the tab the "Opens with" setting names. The setting is read once,
/// when the screen is first built, so changing it never flips a screen that is
/// already open.
class OpeningHome extends StatefulWidget {
  const OpeningHome({super.key});

  @override
  State<OpeningHome> createState() => _OpeningHomeState();
}

class _OpeningHomeState extends State<OpeningHome> {
  late final HomeTab _tab = switch (CollectionScope.storeOf(context)
      .value
      .settings
      .homeView) {
    HomeView.shelf => HomeTab.shelf,
    HomeView.missing => HomeTab.missing,
  };

  @override
  Widget build(BuildContext context) => HomeScreen(tab: _tab);
}

/// Home: the header (the app name on a paper sign, the Overview and Settings
/// stickers), a switch between the Shelf and Not yet owned, and the list of
/// the chosen tab. The scene of the session stands behind all of it, and its
/// middle layers slide a little as the list scrolls.
// TODO(design): search over the list (not built yet).
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.tab,
    this.series,
    this.wishlistOnly = false,
  });

  final HomeTab tab;

  /// The Shelf starts filtered to this series (from an Overview series bar).
  final String? series;

  /// Not yet owned starts with the Wishlist chip on (from the Overview tile).
  final bool wishlistOnly;

  @override
  Widget build(BuildContext context) {
    // The scene is the page: the page lets it show through. The header and
    // the tabs are paper pieces, so no text stands straight on the scene.
    final palette = context.appColors;
    final seeThrough = palette.paper.withValues(alpha: 0);
    return SceneScrollHost(
      child: Scaffold(
        backgroundColor: seeThrough,
        body: TreatMessageHost(
          child: SafeArea(
            child: Column(
              children: [
                const _Header(),
                _TabSwitch(tab: tab),
                Expanded(
                  child: switch (tab) {
                    HomeTab.shelf => ShelfView(series: series),
                    HomeTab.missing => MissingBody(wishlistOnly: wishlistOnly),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The top of Home: the app name on a hanging paper sign and the Overview and
/// Settings stickers.
class _Header extends StatelessWidget {
  const _Header();

  /// The strings of the sign stay short: they only need to reach the top.
  static const double _string = 6;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Big text shrinks the sign to the room beside the stickers: a title
        // never breaks inside a word.
        Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: PencilSignTitle(
                Strings.appName,
                stringLength: _string,
                size: AppTextSizes.headline,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StickerButton(
                pencil: PencilGlyph.overview,
                label: Strings.navOverview,
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.overview),
              ),
              StickerButton(
                pencil: PencilGlyph.settings,
                label: Strings.navSettings,
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.settings),
              ),
              const SizedBox(width: AppSpacing.s),
            ],
          ),
        ),
      ],
    );
  }
}

class _TabSwitch extends StatelessWidget {
  const _TabSwitch({required this.tab});

  final HomeTab tab;

  void _select(BuildContext context, HomeTab next) {
    if (next == tab) return;
    AppRoutes.switchHome(
      context,
      next == HomeTab.shelf ? AppRoutes.shelf : AppRoutes.missing,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.m,
        vertical: AppSpacing.xs,
      ),
      // A Wrap, so a narrow screen or a big font moves a tab down instead of
      // overflowing.
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.xs,
          children: [
            PencilChip(
              label: Strings.tabShelf,
              selected: tab == HomeTab.shelf,
              onSelected: (_) => _select(context, HomeTab.shelf),
            ),
            PencilChip(
              label: Strings.tabMissing,
              index: 1,
              selected: tab == HomeTab.missing,
              onSelected: (_) => _select(context, HomeTab.missing),
            ),
          ],
        ),
      ),
    );
  }
}
