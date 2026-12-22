// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../data/scene_pack_library.dart';
import '../../models/app_settings.dart';
import '../../l10n/l10n.dart';
import '../../strings.dart';
import '../motion/sticky_note_toast.dart';
import '../../theme/app_theme.dart';
import '../book/book.dart';
import '../backup_scope.dart';
import '../collection_scope.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../widgets/coming_later.dart';
import '../widgets/sub_page.dart';
import 'settings/backup_actions.dart';
import 'settings/backup_rows.dart';
import 'settings/catalog_row.dart';
import 'settings/note_row.dart';
import 'settings/pictures_row.dart';
import 'settings/printed_panel.dart';
import 'settings/quick_scan_row.dart';
import 'settings/restore_aside_row.dart';
import 'settings/scene_pack_row.dart';
import 'settings/scenes.dart';
import 'settings/setting_row.dart';
import 'settings/setting_segments.dart';

/// A link or stub line of a group. A row with a [route] opens a screen, a row
/// with an [onTap] runs it, and any other row says Coming later.
class _LinkRow extends StatelessWidget {
  const _LinkRow(this.title, this.state, {this.route, this.onTap});

  final String title;
  final String state;
  final String? route;
  final void Function(BuildContext context)? onTap;

  @override
  Widget build(BuildContext context) {
    final route = this.route;
    return NoteRow(
      title: title,
      state: state,
      arrow: true,
      onTap: () {
        final onTap = this.onTap;
        if (onTap != null) {
          onTap(context);
        } else if (route == null) {
          showComingLater(context);
        } else {
          Navigator.of(context).pushNamed(route);
        }
      },
    );
  }
}

/// Settings: one group after the other on the page, each a tint band behind
/// its title with one standing doodle on it, the rows below split by pencil
/// rules (no box, no card). Every row that has a field in the store is a
/// picker that saves at once; the chosen chip is the one that stands.
// TODO(design): the final row list and order are open (PLAN step 2). Rows with
// 2 to 4 options are one chip group; scenes open their own
// screen.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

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
    final notes = _notes(
      settings,
      store,
      autoCopy: BackupScope.autoCopyOf(context).supported,
      answer: (message) => StickyNoteToast.show(context, message: message),
    );
    return SubPage.slivers(
      title: Strings.settingsTitle,
      slivers: [
        SliverList.builder(
          itemCount: notes.length,
          itemBuilder: (context, index) => _Group(
            title: notes[index].title,
            doodle: notes[index].doodle,
            index: index,
            rows: notes[index].rows,
          ),
        ),
      ],
    );
  }
}

class _NoteData {
  const _NoteData(this.title, this.doodle, this.rows);

  final String title;

  /// The tiny doodle by the title (style guide section 8).
  final PencilDoodleKind doodle;
  final List<Widget> rows;
}

List<_NoteData> _notes(
  AppSettings settings,
  CollectionStore store, {
  required bool autoCopy,
  required void Function(String message) answer,
}) {
  void change(AppSettings Function(AppSettings) edit) =>
      store.updateSettings(edit);
  final scene = sceneById(settings.scenery, unlocked: settings.unlockedScenes);
  final languages = [
    SegmentOption('en', Strings.languageEnglish),
    SegmentOption('nb', Strings.languageNorwegian),
    SegmentOption('fi', Strings.languageFinnish),
    SegmentOption('sv', Strings.languageSwedish),
  ];
  // The chip of the language on screen, also before the user chose one.
  final language = languages.firstWhere(
    (o) => o.value == L10n.language,
    orElse: () => languages.first,
  );
  return [
    _NoteData(Strings.groupLook, PencilDoodleKind.mountain, [
      _LinkRow(
        Strings.sceneryTitle,
        scene == null
            ? Strings.sceneryRandomState
            : Strings.sceneryFixedState(scene.title),
        route: AppRoutes.scenery,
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
          change((s) => s.copyWith(motion: v));
          // A small answer to a choice that can feel like a confession.
          if (v == MotionSetting.reduced && settings.motion != v) {
            answer(Strings.answerStill);
          }
        },
      ),
      SettingRow<UiSize>(
        title: Strings.uiSizeTitle,
        state: switch (settings.uiSize) {
          UiSize.normal => Strings.uiSizeNormalState,
          UiSize.large => Strings.uiSizeLargeState,
          UiSize.extraLarge => Strings.uiSizeExtraLargeState,
        },
        options: [
          SegmentOption(UiSize.normal, Strings.uiSizeNormal),
          SegmentOption(UiSize.large, Strings.uiSizeLarge),
          SegmentOption(UiSize.extraLarge, Strings.uiSizeExtraLarge),
        ],
        value: settings.uiSize,
        onChanged: (v) {
          change((s) => s.copyWith(uiSize: v));
          if (v != UiSize.normal && v.factor > settings.uiSize.factor) {
            answer(Strings.answerBigText);
          }
        },
      ),
    ]),
    _NoteData(Strings.groupCollection, PencilDoodleKind.cup, [
      SettingRow<HomeView>(
        title: Strings.defaultViewTitle,
        state: switch (settings.homeView) {
          HomeView.shelf => Strings.defaultViewShelfState,
          HomeView.missing => Strings.defaultViewMissingState,
        },
        options: [
          SegmentOption(HomeView.shelf, Strings.defaultViewShelf),
          SegmentOption(HomeView.missing, Strings.defaultViewMissing),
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
      SettingRow<bool>(
        title: Strings.scanAutoTitle,
        state: settings.autoAddScans
            ? Strings.scanAutoOnState
            : Strings.scanAutoOffState,
        options: [
          SegmentOption(false, Strings.settingOff),
          SegmentOption(true, Strings.settingOn),
        ],
        value: settings.autoAddScans,
        onChanged: (v) => change((s) => s.copyWith(autoAddScans: v)),
      ),
    ]),
    _NoteData(Strings.groupLanguage, PencilDoodleKind.globe, [
      // The note heading names the row. The state line repeats the chosen
      // language, which every language writes the same way.
      SettingRow<String>(
        state: language.label,
        options: languages,
        value: language.value,
        onChanged: (v) => change((s) => s.copyWith(language: v)),
      ),
    ]),
    _NoteData(Strings.groupCatalog, PencilDoodleKind.book, [CatalogRow()]),
    _NoteData(Strings.groupBackup, PencilDoodleKind.box, [
      const DataStaysRow(),
      const BackupFileRow(),
      RestoreAsideRow(
        child: _LinkRow(
          Strings.importTitle,
          Strings.importState,
          onTap: importBackup,
        ),
      ),
      if (autoCopy) const AutoCopyRow(),
      const BackupSizeRow(),
      const RemindRow(),
      _LinkRow(
        Strings.newPhoneTitle,
        Strings.newPhoneState,
        route: AppRoutes.newPhone,
      ),
    ]),
    _NoteData(Strings.groupPictures, PencilDoodleKind.frame, [
      PicturesRow(),
      ScenePackRow(),
      QuickScanRow(),
    ]),
    _NoteData(Strings.groupThanks, PencilDoodleKind.flower, [
      _LinkRow(
        Strings.sponsorsTitle,
        Strings.sponsorsState,
        route: AppRoutes.sponsors,
      ),
    ]),
    _NoteData(Strings.groupAbout, PencilDoodleKind.letter, [
      _LinkRow(Strings.aboutTitle, Strings.aboutState, route: AppRoutes.about),
    ]),
  ];
}

/// The tints of the settings panels, in turn. Lavender is last: a selected
/// chip is a lavender wash, so it must not sit on a lavender panel (the
/// three panels of chips are the first three). Lamp is not the top panel: at
/// night it is the heaviest fill of the page.
const List<PencilTint> settingsNoteTints = [
  PencilTint.spruce,
  PencilTint.lamp,
  PencilTint.heart,
  PencilTint.lavender,
];

class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.doodle,
    required this.index,
    required this.rows,
  });

  final String title;
  final PencilDoodleKind doodle;
  final int index;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    // No box: a group is a tint band behind its title with the doodle
    // standing on it, and the rows below it, split by pencil rules.
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroupHeader(title: title, doodle: doodle, index: index),
          const SizedBox(height: AppSpacing.s),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const PrintedRule(),
            rows[i],
          ],
        ],
      ),
    );
  }
}

/// The title of a group, printed on a band of its tint, and the doodle that
/// stands on the band's lower edge at the top right: 60 dp, with a die-cut
/// edge and a flat shadow. The band is part of the print and never moves.
class SettingsGroupHeader extends StatelessWidget {
  const SettingsGroupHeader({
    super.key,
    required this.title,
    required this.doodle,
    required this.index,
  });

  final String title;
  final PencilDoodleKind doodle;
  final int index;

  /// The band's height, and how far the doodle rises over its top.
  static const double band = 44;
  static const double doodleSize = PencilDoodleSticker.defaultSize;

  /// The tint of the band: the four note tints in turn, so neighbours differ.
  PencilTint get tint => settingsNoteTints[index % settingsNoteTints.length];

  @override
  Widget build(BuildContext context) {
    final c = context.pencil.colors;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: doodleSize - band),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.noteFill(tint),
              border: Border(
                bottom: BorderSide(
                  color: c.pencil.withValues(alpha: 0.6),
                  width: PencilTokens.smallLineWidth,
                ),
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: band),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.m,
                  AppSpacing.xs,
                  doodleSize + AppSpacing.m,
                  AppSpacing.xs,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PencilSectionTitle(title, first: true),
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: AppSpacing.s,
          bottom: 0,
          child: StandUp(
            depth: BookDepth.floor,
            order: index,
            child: PencilDoodleSticker(doodle),
          ),
        ),
      ],
    );
  }
}
