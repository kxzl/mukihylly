// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../../models/app_settings.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../routes.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/mug_image.dart';
import '../widgets/sticker_button.dart';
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

/// Home: the app bar with the Overview and Settings stickers, a switch between
/// the Shelf and Not yet owned, and the list of the chosen tab.
// TODO(design): the scene art behind the app bar comes with the scenery task.
// TODO(design): search over the list (not built yet).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.tab});

  final HomeTab tab;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(Strings.appName),
        actions: [
          // TODO(design): the stickers sit on a plain disc. Check them over
          // every scene, in pencil and ink, and in dark mode.
          StickerButton(
            icon: Icons.bar_chart,
            label: Strings.navOverview,
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.overview),
          ),
          StickerButton(
            icon: Icons.settings,
            label: Strings.navSettings,
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.settings),
          ),
          const SizedBox(width: AppSpacing.s),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _TabSwitch(tab: tab),
            Expanded(
              child: switch (tab) {
                HomeTab.shelf => const ShelfView(),
                HomeTab.missing => const _MissingBody(),
              },
            ),
          ],
        ),
      ),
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
        vertical: AppSpacing.s,
      ),
      child: Row(
        spacing: AppSpacing.s,
        children: [
          ChoiceChip(
            label: const Text(Strings.tabShelf),
            selected: tab == HomeTab.shelf,
            onSelected: (_) => _select(context, HomeTab.shelf),
          ),
          ChoiceChip(
            label: const Text(Strings.tabMissing),
            selected: tab == HomeTab.missing,
            onSelected: (_) => _select(context, HomeTab.missing),
          ),
        ],
      ),
    );
  }
}

/// Every catalog mug that is not owned. With no marks yet, that is all of them.
// TODO(design): filters. The prototype uses two groups in one row: availability
// (one of all, in shops, retired) and edition (seasonal, limited, both can be
// on). Issue 14 says two groups combined with AND (README "Not decided" 1).
// TODO(design): sort by name, year or series (README "Not decided" 2).
class _MissingBody extends StatelessWidget {
  const _MissingBody();

  @override
  Widget build(BuildContext context) {
    final state = CatalogScope.of(context);
    final catalog = state.catalog;
    if (catalog == null) {
      return CatalogPending(state: state);
    }
    final mugs = catalog.mugs;
    if (mugs.isEmpty) {
      return const Center(child: Text(Strings.allOwned));
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(Strings.mugCount(mugs.length)),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: mugs.length,
            itemBuilder: (context, index) =>
                _MugRow(key: ValueKey(mugs[index].id), mug: mugs[index]),
          ),
        ),
      ],
    );
  }
}

class _MugRow extends StatelessWidget {
  const _MugRow({super.key, required this.mug});

  final Mug mug;

  @override
  Widget build(BuildContext context) {
    final meta = Strings.mugMeta(mug.year, mug.series);
    return ListTile(
      leading: const MugImage(image: null, size: 48),
      title: Text(mug.name),
      subtitle: meta == null ? null : Text(meta),
      onTap: () => AppRoutes.openMug(context, mug.id),
    );
  }
}
