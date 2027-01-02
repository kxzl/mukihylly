// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../config.dart';
import '../../../data/collection_store.dart';
import '../../../data/scene_pack_library.dart';
import '../../../models/app_settings.dart';
import '../../../strings.dart';
import '../../../theme/app_theme.dart';
import '../../backup_scope.dart';
import '../../collection_scope.dart';
import '../../motion/sticky_note_toast.dart';
import '../../routes.dart';
import '../../widgets/sub_page.dart';
import '../../widgets/toggle_mark.dart';
import 'backup_actions.dart';
import 'backup_rows.dart';
import 'catalog_row.dart';
import 'note_row.dart';
import 'pictures_row.dart';
import 'printed_panel.dart';
import 'quick_scan_row.dart';
import 'restore_aside_row.dart';
import 'room.dart';
import 'scene_pack_row.dart';
import 'scenes.dart';
import 'setting_row.dart';
import 'setting_segments.dart';

/// A short page under Settings: its rows, split by pencil rules.
class _RowsPage extends StatelessWidget {
  const _RowsPage({required this.title, required this.rows, this.tail});

  final String title;
  final List<Widget> rows;

  /// A last row that brings its own rule, as it may be nothing.
  final Widget? tail;

  @override
  Widget build(BuildContext context) => SubPage.slivers(
    title: title,
    slivers: [
      SliverList.separated(
        itemCount: rows.length,
        itemBuilder: (context, index) => rows[index],
        separatorBuilder: (context, index) => const PrintedRule(),
      ),
      if (tail case final last?) SliverToBoxAdapter(child: last),
      const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.l)),
    ],
  );
}

/// Keep my mugs safe: what is true now, one button, then the automatic copy,
/// bringing a copy back and moving to a new phone.
class SafeScreen extends StatefulWidget {
  const SafeScreen({super.key});

  @override
  State<SafeScreen> createState() => _SafeScreenState();
}

class _SafeScreenState extends State<SafeScreen> {
  /// When the collection could not be read, the way back to the mugs comes
  /// first. Read once, so the rows do not move while the page is open.
  late final bool _unread = () {
    final store = CollectionScope.storeOf(context);
    return store.staysReadOnly || store.keptBadFile;
  }();

  /// Counts the kept collections deleted here: the size is measured again.
  int _deleted = 0;

  Widget _aside(Widget child) => RestoreAsideRow(
    onDeleted: () => setState(() => _deleted++),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final bringCopy = NoteRow(
      title: Strings.importTitle,
      state: Strings.importState,
      onTap: () => importBackup(context),
    );
    return _RowsPage(
      title: Strings.safeTitle,
      rows: [
        if (_unread) _aside(const SizedBox.shrink()),
        const CopyNowRow(),
        if (BackupScope.autoCopyOf(context).supported) const AutoCopyRow(),
        if (_unread) bringCopy else _aside(bringCopy),
        NoteRow(
          title: Strings.newPhoneTitle,
          state: Strings.newPhoneState,
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.newPhone),
        ),
        const RemindRow(),
        BackupSizeRow(key: ValueKey(_deleted)),
        const DataStaysRow(),
      ],
    );
  }
}

/// Pictures and camera: the downloads.
class PicturesScreen extends StatelessWidget {
  const PicturesScreen({super.key});

  @override
  Widget build(BuildContext context) => _RowsPage(
    title: AppConfig.catalogPictures
        ? Strings.picturesPageTitle
        : Strings.scenesPageTitle,
    rows: [
      if (AppConfig.catalogPictures) const PicturesRow(),
      const ScenePackRow(),
      const QuickScanRow(),
      const CatalogRow(),
    ],
    tail: const RoomRow(),
  );
}

/// Look: scenery, light or dark, lines and letters, motion.
class LookScreen extends StatelessWidget {
  const LookScreen({super.key});

  // The Scenery row names the chosen scene, which may come from the scene
  // pack: it rebuilds when the pack comes or goes.
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ScenePackLibrary.installed,
    builder: (context, _, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    bool change(AppSettings Function(AppSettings) edit) =>
        _change(context, store, edit);
    final scene = sceneById(
      settings.scenery,
      unlocked: settings.unlockedScenes,
    );
    return _RowsPage(
      title: Strings.groupLook,
      rows: [
        NoteRow(
          title: Strings.sceneryTitle,
          state: scene == null
              ? Strings.sceneryRandomState
              : Strings.sceneryFixedState(scene.name),
          onTap: () => Navigator.of(context).pushNamed(AppRoutes.scenery),
        ),
        SettingRow<ThemeSetting>(
          title: Strings.themeTitle,
          state: switch (settings.theme) {
            ThemeSetting.system => Strings.themeSystemState,
            ThemeSetting.light => Strings.themeLightState,
            ThemeSetting.dark => Strings.themeDarkState,
          },
          options: [
            SegmentOption(ThemeSetting.system, Strings.themeSystem),
            SegmentOption(ThemeSetting.light, Strings.themeLight),
            SegmentOption(ThemeSetting.dark, Strings.themeDark),
          ],
          value: settings.theme,
          onChanged: (v) => change((s) => s.copyWith(theme: v)),
        ),
        SettingRow<ClearSetting>(
          title: Strings.clearTitle,
          state: switch (settings.clear) {
            ClearSetting.system => Strings.clearSystemState,
            ClearSetting.normal => Strings.clearOffState,
            ClearSetting.clear => Strings.clearOnState,
          },
          options: [
            SegmentOption(ClearSetting.system, Strings.themeSystem),
            SegmentOption(ClearSetting.normal, Strings.clearOff),
            SegmentOption(ClearSetting.clear, Strings.clearOn),
          ],
          value: settings.clear,
          onChanged: (v) => change((s) => s.copyWith(clear: v)),
        ),
        SettingRow<MotionSetting>(
          title: Strings.motionTitle,
          state: switch (settings.motion) {
            MotionSetting.system => Strings.motionSystemState,
            MotionSetting.full => Strings.motionFullState,
            MotionSetting.reduced => Strings.motionReducedState,
          },
          options: [
            SegmentOption(MotionSetting.system, Strings.motionSystem),
            SegmentOption(MotionSetting.full, Strings.motionFull),
            SegmentOption(MotionSetting.reduced, Strings.motionReduced),
          ],
          value: settings.motion,
          onChanged: (v) {
            if (!change((s) => s.copyWith(motion: v))) return;
            // A small answer to a choice that can feel like a confession.
            if (v == MotionSetting.reduced && settings.motion != v) {
              StickyNoteToast.show(context, message: Strings.answerStill);
            }
          },
        ),
      ],
    );
  }
}

/// Changes a setting. False, and a note says why, in a session that saves
/// nothing.
bool _change(
  BuildContext context,
  CollectionStore store,
  AppSettings Function(AppSettings) edit,
) {
  if (refuseIfReadOnly(context, store)) return false;
  store.updateSettings(edit);
  return true;
}

/// Order and money: what the app opens with, the order and the money.
class MyMugsScreen extends StatelessWidget {
  const MyMugsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    void change(AppSettings Function(AppSettings) edit) =>
        _change(context, store, edit);
    return _RowsPage(
      title: Strings.orderTitle,
      rows: [
        SettingRow<HomeView>(
          title: Strings.defaultViewTitle,
          state: switch (settings.homeView) {
            HomeView.shelf => Strings.defaultViewShelfState,
            HomeView.missing => Strings.defaultViewMissingState,
          },
          options: [
            SegmentOption(HomeView.shelf, Strings.tabShelf),
            SegmentOption(HomeView.missing, Strings.tabMissing),
          ],
          value: settings.homeView,
          onChanged: (v) => change((s) => s.copyWith(homeView: v)),
        ),
        SettingRow<SortOrder>(
          title: Strings.sortTitle,
          state: switch (settings.sort) {
            SortOrder.name => Strings.sortNameState,
            SortOrder.year => Strings.sortYearState,
            SortOrder.series => Strings.sortSeriesState,
            SortOrder.owned => Strings.sortOwnedState,
          },
          options: [
            SegmentOption(SortOrder.name, Strings.sortName),
            SegmentOption(SortOrder.year, Strings.sortYear),
            SegmentOption(SortOrder.series, Strings.sortSeries),
            SegmentOption(SortOrder.owned, Strings.sortOwned),
          ],
          value: settings.sort,
          onChanged: (v) => change((s) => s.copyWith(sort: v)),
        ),
        SettingRow<DisplayCurrency>(
          title: Strings.currencyTitle,
          state: Strings.currencyState(settings.currency.code),
          note: Strings.currencyNote,
          options: [
            for (final c in DisplayCurrency.values) SegmentOption(c, c.code),
          ],
          value: settings.currency,
          onChanged: (v) => change((s) => s.copyWith(currency: v)),
        ),
      ],
    );
  }
}
