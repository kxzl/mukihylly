// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../routes.dart';
import '../icons/pencil_icons.dart';
import '../widgets/coming_later.dart';
import '../widgets/sub_page.dart';
import 'settings/backup_actions.dart';
import 'settings/scenes.dart';
import 'settings/setting_segments.dart';
import 'settings/setting_row.dart';

/// The tints a note can have, in the order the notes use them.
enum _Tint { lamp, lavender, spruce, heart }

/// A link or stub line of a note. A row with a [route] opens a screen, a row
/// with an [onTap] runs it, and any other row says Coming later.
class _LinkRow extends StatelessWidget {
  const _LinkRow(this.title, this.state, {this.route, this.onTap});

  final String title;
  final String state;
  final String? route;
  final void Function(BuildContext context)? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final route = this.route;
    return ListTile(
      textColor: colors.noteInk,
      iconColor: colors.noteInk,
      subtitleTextStyle: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: colors.noteInkSoft),
      title: Text(title),
      subtitle: Text(state),
      trailing: PencilIcon(PencilGlyph.forward, ink: colors.noteInk),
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

/// Settings: the inside cover with one note per group. Every row that has a
/// field in the store is a picker that saves at once.
// TODO(design): the pin or tape on each note and the doodles come later.
// TODO(design): the final row list and order are open (PLAN step 2). Rows with
// 2 to 4 options are one joined segmented control; scenes open their own
// screen.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    final notes = _notes(settings, store);
    return SubPage(
      title: Strings.settingsTitle,
      body: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.m),
        itemCount: notes.length,
        itemBuilder: (context, index) => _Note(
          title: notes[index].title,
          tint: notes[index].tint,
          index: index,
          rows: notes[index].rows,
        ),
      ),
    );
  }
}

class _NoteData {
  const _NoteData(this.title, this.tint, this.rows);

  final String title;
  final _Tint tint;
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
    _NoteData(Strings.groupLook, _Tint.lamp, [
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
    _NoteData(Strings.groupCollection, _Tint.lavender, [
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
    _NoteData(Strings.groupLanguage, _Tint.spruce, [
      // The note heading names the row. The state line repeats the chosen
      // language, which every language writes the same way.
      SettingRow<String>(
        state: language.label,
        options: languages,
        value: language.value,
        onChanged: (v) => change((s) => s.copyWith(language: v)),
      ),
    ]),
    _NoteData(Strings.groupCatalog, _Tint.heart, [
      _LinkRow(Strings.catalogTitle, Strings.catalogCheck),
    ]),
    _NoteData(Strings.groupBackup, _Tint.lamp, [
      _LinkRow(
        Strings.exportTitle,
        Strings.exportState,
        onTap: exportBackup,
      ),
      _LinkRow(
        Strings.importTitle,
        Strings.importState,
        onTap: importBackup,
      ),
    ]),
    _NoteData(Strings.groupPictures, _Tint.lavender, [
      _LinkRow(Strings.picturesTitle, Strings.picturesState),
    ]),
    _NoteData(Strings.groupThanks, _Tint.heart, [
      _LinkRow(
        Strings.thanksTitle,
        Strings.thanksState,
        route: AppRoutes.thanks,
      ),
    ]),
    _NoteData(Strings.groupAbout, _Tint.spruce, [
      _LinkRow(Strings.aboutTitle, Strings.aboutState, route: AppRoutes.about),
    ]),
  ];
}

/// Fixed tilts in degrees, one per note position (never random per frame).
const List<double> _tilts = [-1.6, 1.2, -0.8, 1.8, -1.9, 0.9, -1.2, 1.5];

class _Note extends StatelessWidget {
  const _Note({
    required this.title,
    required this.tint,
    required this.index,
    required this.rows,
  });

  final String title;
  final _Tint tint;
  final int index;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final fill = switch (tint) {
      _Tint.lamp => colors.noteLamp,
      _Tint.lavender => colors.noteLavender,
      _Tint.spruce => colors.noteSpruce,
      _Tint.heart => colors.noteHeart,
    };
    // Notes are dimmed pastels in dark mode, so their text uses the note inks.
    return Transform.rotate(
      angle: AppSticker.tilt(_tilts[index % _tilts.length]),
      child: Card(
        color: fill,
        shape: context.appSticker.noteShape,
        margin: const EdgeInsets.only(bottom: AppSpacing.m),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.s),
                child: Text(
                  title,
                  style: text.titleLarge?.copyWith(color: colors.noteInk),
                ),
              ),
              ...rows,
            ],
          ),
        ),
      ),
    );
  }
}
