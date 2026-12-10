// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../book/book.dart';
import '../collection_scope.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../widgets/coming_later.dart';
import '../widgets/sub_page.dart';
import 'settings/backup_actions.dart';
import 'settings/catalog_row.dart';
import 'settings/note_row.dart';
import 'settings/pictures_row.dart';
import 'settings/printed_panel.dart';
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

/// Settings: one tinted printed panel per group, with one standing doodle by
/// its title. Every row that has a field in the store is a picker that saves
/// at once; the chosen chip is the one that stands.
// TODO(design): the final row list and order are open (PLAN step 2). Rows with
// 2 to 4 options are one chip group; scenes open their own
// screen.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    final notes = _notes(settings, store);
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

List<_NoteData> _notes(AppSettings settings, CollectionStore store) {
  void change(AppSettings Function(AppSettings) edit) =>
      store.updateSettings(edit);
  final scene = sceneById(settings.scenery, unlocked: settings.unlockedScenes);
  final languages = [
    SegmentOption('en', Strings.languageEnglish),
    SegmentOption('nb', Strings.languageNorwegian),
    SegmentOption('fi', Strings.languageFinnish),
    SegmentOption('sv', Strings.languageSwedish),
  ];
  // A code this app does not know is shown as English, as `L10n` reads it.
  final language = languages.firstWhere(
    (o) => o.value == settings.language,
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
        onChanged: (v) => change((s) => s.copyWith(motion: v)),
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
        },
        options: [
          SegmentOption(SortOrder.name, Strings.sortName),
          SegmentOption(SortOrder.year, Strings.sortYear),
          SegmentOption(SortOrder.series, Strings.sortSeries),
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
      _LinkRow(Strings.exportTitle, Strings.exportState, onTap: exportBackup),
      _LinkRow(Strings.importTitle, Strings.importState, onTap: importBackup),
    ]),
    _NoteData(Strings.groupPictures, PencilDoodleKind.frame, [PicturesRow()]),
    _NoteData(Strings.groupThanks, PencilDoodleKind.flower, [
      _LinkRow(
        Strings.thanksTitle,
        Strings.thanksState,
        route: AppRoutes.thanks,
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
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.m),
      child: PrintedPanel(
        // The four tints in turn, so neighbours differ.
        tint: settingsNoteTints[index % settingsNoteTints.length],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              spacing: AppSpacing.s,
              children: [
                // The one piece of the panel that stands up, with its own
                // flat cast shadow.
                StandUp(
                  depth: BookDepth.floor,
                  order: index,
                  child: PencilDoodle.note(doodle),
                ),
                Expanded(child: PencilSectionTitle(title, first: true)),
              ],
            ),
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const PrintedRule(onNote: true),
              rows[i],
            ],
          ],
        ),
      ),
    );
  }
}
