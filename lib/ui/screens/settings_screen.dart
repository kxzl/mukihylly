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

class _Group {
  const _Group(this.title, this.rows);

  final String title;
  final List<_Row> rows;
}

// TODO(design): rows with 2 or 3 options become inline pills, longer lists
// open their own screen (README "Not decided" 11). The final row list and
// order are open too (PLAN step 2). All rows but the three links are stubs.
const List<_Group> _groups = [
  _Group(Strings.groupLook, [
    _Row(
      Strings.sceneryTitle,
      Strings.sceneryState,
      route: AppRoutes.scenery,
    ),
    _Row(Strings.themeTitle, Strings.themeState),
    _Row(Strings.motionTitle, Strings.motionState),
  ]),
  _Group(Strings.groupCollection, [
    _Row(Strings.defaultViewTitle, Strings.defaultViewState),
    _Row(Strings.sortTitle, Strings.sortState),
    _Row(Strings.currencyTitle, Strings.currencyState),
  ]),
  _Group(Strings.groupLanguage, [
    _Row(Strings.languageTitle, Strings.languageState),
  ]),
  _Group(Strings.groupCatalog, [
    _Row(Strings.catalogTitle, Strings.catalogCheck),
  ]),
  _Group(Strings.groupBackup, [
    _Row(Strings.exportTitle, Strings.exportState),
    _Row(Strings.importTitle, Strings.importState),
  ]),
  _Group(Strings.groupPictures, [
    _Row(Strings.picturesTitle, Strings.picturesState),
  ]),
  _Group(Strings.groupThanks, [
    _Row(Strings.thanksTitle, Strings.thanksState, route: AppRoutes.thanks),
  ]),
  _Group(Strings.groupAbout, [
    _Row(Strings.aboutTitle, Strings.aboutState, route: AppRoutes.about),
  ]),
];

/// Settings: the inside cover with one note per group.
// TODO(design): sticky-note look (tints, tilt, pin) comes with the theme and
// motion kits.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: Strings.settingsTitle,
      body: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.m),
        itemCount: _groups.length,
        itemBuilder: (context, index) => _Note(group: _groups[index]),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.group});

  final _Group group;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.m),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.s),
              child: Text(group.title, style: text.titleLarge),
            ),
            for (final row in group.rows)
              ListTile(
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
    );
  }
}
