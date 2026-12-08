// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_scope.dart';
import '../routes.dart';
import '../widgets/catalog_pending.dart';
import '../widgets/mug_image.dart';
import '../widgets/sticker_button.dart';

/// The two pages of the home screen.
enum HomeTab { shelf, missing }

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
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.overview),
          ),
          StickerButton(
            icon: Icons.settings,
            label: Strings.navSettings,
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings),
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
                HomeTab.shelf => const _ShelfBody(),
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

/// The owned mugs. No marks exist yet, so this is the empty shelf.
// TODO(design): the shelf of planks with three mugs per plank, the sleepy mug
// doodle and the quick "I own it" place (README "Not decided" 5 and 6).
class _ShelfBody extends StatelessWidget {
  const _ShelfBody();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.m,
          children: [
            const MugImage(image: null, size: 96),
            Text(
              Strings.emptyShelfTitle,
              style: text.titleMedium,
              textAlign: TextAlign.center,
            ),
            FilledButton(
              onPressed: () => AppRoutes.switchHome(context, AppRoutes.missing),
              child: const Text(Strings.emptyShelfButton),
            ),
          ],
        ),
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
            itemBuilder: (context, index) => _MugRow(
              key: ValueKey(mugs[index].id),
              mug: mugs[index],
            ),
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
