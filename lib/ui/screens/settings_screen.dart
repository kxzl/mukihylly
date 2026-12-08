// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/collection_store.dart';
import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../collection_scope.dart';
import '../routes.dart';
import '../widgets/coming_later.dart';
import '../widgets/sub_page.dart';
import 'settings/scenes.dart';
import 'settings/setting_pills.dart';
import 'settings/setting_row.dart';

/// The tints a note can have, in the order the notes use them.
enum _Tint { lamp, lavender, spruce, heart }

/// A link or stub line of a note. A row with a [route] opens a screen; any
/// other row says Coming later.
class _LinkRow extends StatelessWidget {
  const _LinkRow(this.title, this.state, {this.route});

  final String title;
  final String state;
  final String? route;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final route = this.route;
    return ListTile(
      textColor: colors.inkFixed,
      iconColor: colors.inkFixed,
      subtitleTextStyle: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: colors.inkFixedSoft),
      title: Text(title),
      subtitle: Text(state),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => route == null
          ? showComingLater(context)
          : Navigator.of(context).pushNamed(route),
    );
  }
}

/// Settings: the inside cover with one note per group. Every row that has a
/// field in the store is a picker that saves at once.
// TODO(design): the pin or tape on each note and the doodles come later.
// TODO(design): rows with 2 to 4 options are inline pills, scenes open their
// own screen (README "Not decided" 11). The final row list and order are
// open too (PLAN step 2). The prototype's Motion has no Full pill.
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
  final scene = sceneById(settings.scenery);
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
        options: const [
          PillOption(ThemeSetting.system, Strings.themeSystem),
          PillOption(ThemeSetting.light, Strings.themeLight),
          PillOption(ThemeSetting.dark, Strings.themeDark),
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
        options: const [
          PillOption(MotionSetting.system, Strings.motionSystem),
          PillOption(MotionSetting.full, Strings.motionFull),
          PillOption(MotionSetting.reduced, Strings.motionReduced),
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
        options: const [
          PillOption(HomeView.shelf, Strings.defaultViewShelf),
          PillOption(HomeView.missing, Strings.defaultViewMissing),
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
        options: const [
          PillOption(SortOrder.name, Strings.sortName),
          PillOption(SortOrder.year, Strings.sortYear),
          PillOption(SortOrder.series, Strings.sortSeries),
        ],
        value: settings.sort,
        onChanged: (v) => change((s) => s.copyWith(sort: v)),
      ),
      SettingRow<DisplayCurrency>(
        title: Strings.currencyTitle,
        state: Strings.currencyState(settings.currency.code),
        note: Strings.currencyNote,
        options: [
          for (final c in DisplayCurrency.values) PillOption(c, c.code),
        ],
        value: settings.currency,
        onChanged: (v) => change((s) => s.copyWith(currency: v)),
      ),
    ]),
    _NoteData(Strings.groupLanguage, _Tint.spruce, [
      // TODO(design): English only until more languages exist. The other
      // pills are shown but cannot be picked.
      SettingRow<String>(
        title: Strings.languageTitle,
        state: Strings.languageState,
        options: const [
          PillOption('en', Strings.languageEnglish),
          PillOption('nb', Strings.languageNorwegian, enabled: false),
          PillOption('fi', Strings.languageFinnish, enabled: false),
          PillOption('sv', Strings.languageSwedish, enabled: false),
        ],
        value: 'en',
        onChanged: (v) => change((s) => s.copyWith(language: v)),
      ),
    ]),
    const _NoteData(Strings.groupCatalog, _Tint.heart, [
      _LinkRow(Strings.catalogTitle, Strings.catalogCheck),
    ]),
    const _NoteData(Strings.groupBackup, _Tint.lamp, [
      _LinkRow(Strings.exportTitle, Strings.exportState),
      _LinkRow(Strings.importTitle, Strings.importState),
    ]),
    const _NoteData(Strings.groupPictures, _Tint.lavender, [
      _LinkRow(Strings.picturesTitle, Strings.picturesState),
    ]),
    const _NoteData(Strings.groupThanks, _Tint.heart, [
      _LinkRow(
        Strings.thanksTitle,
        Strings.thanksState,
        route: AppRoutes.thanks,
      ),
    ]),
    const _NoteData(Strings.groupAbout, _Tint.spruce, [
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
      _Tint.lamp => colors.tintLamp,
      _Tint.lavender => colors.tintLavender,
      _Tint.spruce => colors.tintSpruce,
      _Tint.heart => colors.tintHeart,
    };
    // Notes stay light in both themes, so their text uses the fixed inks.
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
                  style: text.titleLarge?.copyWith(color: colors.inkFixed),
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
