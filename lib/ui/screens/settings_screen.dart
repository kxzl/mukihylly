// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../routes.dart';
import '../widgets/coming_later.dart';
import '../widgets/sub_page.dart';

/// One line in a settings note. A row with a [route] opens a screen; any other
/// row is a stub for now.
class _Row {
  const _Row(this.title, this.state, {this.route});

  final String title;
  final String state;
  final String? route;
}

/// The tints a note can have, in the order the notes use them.
enum _Tint { lamp, lavender, spruce, heart }

class _Group {
  const _Group(this.title, this.tint, this.rows);

  final String title;
  final _Tint tint;
  final List<_Row> rows;
}

// TODO(design): rows with 2 or 3 options become inline pills, longer lists
// open their own screen (README "Not decided" 11). The final row list and
// order are open too (PLAN step 2). All rows but the three links are stubs.
const List<_Group> _groups = [
  _Group(Strings.groupLook, _Tint.lamp, [
    _Row(
      Strings.sceneryTitle,
      Strings.sceneryState,
      route: AppRoutes.scenery,
    ),
    _Row(Strings.themeTitle, Strings.themeState),
    _Row(Strings.motionTitle, Strings.motionState),
  ]),
  _Group(Strings.groupCollection, _Tint.lavender, [
    _Row(Strings.defaultViewTitle, Strings.defaultViewState),
    _Row(Strings.sortTitle, Strings.sortState),
    _Row(Strings.currencyTitle, Strings.currencyState),
  ]),
  _Group(Strings.groupLanguage, _Tint.spruce, [
    _Row(Strings.languageTitle, Strings.languageState),
  ]),
  _Group(Strings.groupCatalog, _Tint.heart, [
    _Row(Strings.catalogTitle, Strings.catalogCheck),
  ]),
  _Group(Strings.groupBackup, _Tint.lamp, [
    _Row(Strings.exportTitle, Strings.exportState),
    _Row(Strings.importTitle, Strings.importState),
  ]),
  _Group(Strings.groupPictures, _Tint.lavender, [
    _Row(Strings.picturesTitle, Strings.picturesState),
  ]),
  _Group(Strings.groupThanks, _Tint.heart, [
    _Row(Strings.thanksTitle, Strings.thanksState, route: AppRoutes.thanks),
  ]),
  _Group(Strings.groupAbout, _Tint.spruce, [
    _Row(Strings.aboutTitle, Strings.aboutState, route: AppRoutes.about),
  ]),
];

/// Settings: the inside cover with one note per group.
// TODO(design): the pin or tape on each note and the doodles come later.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: Strings.settingsTitle,
      body: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.m),
        itemCount: _groups.length,
        itemBuilder: (context, index) =>
            _Note(group: _groups[index], index: index),
      ),
    );
  }
}

/// Fixed tilts in degrees, one per note position (never random per frame).
const List<double> _tilts = [-1.6, 1.2, -0.8, 1.8, -1.9, 0.9, -1.2, 1.5];

class _Note extends StatelessWidget {
  const _Note({required this.group, required this.index});

  final _Group group;
  final int index;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final tint = switch (group.tint) {
      _Tint.lamp => colors.tintLamp,
      _Tint.lavender => colors.tintLavender,
      _Tint.spruce => colors.tintSpruce,
      _Tint.heart => colors.tintHeart,
    };
    // Notes stay light in both themes, so their text uses the fixed inks.
    return Transform.rotate(
      angle: AppSticker.tilt(_tilts[index % _tilts.length]),
      child: Card(
        color: tint,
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
                  group.title,
                  style: text.titleLarge?.copyWith(color: colors.inkFixed),
                ),
              ),
              for (final row in group.rows)
                ListTile(
                  textColor: colors.inkFixed,
                  iconColor: colors.inkFixed,
                  subtitleTextStyle: text.bodyMedium?.copyWith(
                    color: colors.inkFixedSoft,
                  ),
                  title: Text(row.title),
                  subtitle: Text(row.state),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    final route = row.route;
                    if (route == null) {
                      showComingLater(context);
                    } else {
                      Navigator.of(context).pushNamed(route);
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
