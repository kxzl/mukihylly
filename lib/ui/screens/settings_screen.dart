// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../backup_scope.dart';
import '../collection_scope.dart';
import '../motion/sticky_note_toast.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../ui_scale.dart';
import '../widgets/sub_page.dart';
import 'settings/backup_actions.dart';
import 'settings/note_row.dart';
import 'settings/printed_panel.dart';
import 'settings/setting_row.dart';
import 'settings/setting_segments.dart';

/// Settings, as the contents page of the book: text size and language are set
/// right here, and every other group is one line that says its state in words
/// and opens a short page (`settings/pages.dart`).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    void change(AppSettings Function(AppSettings) edit) =>
        store.updateSettings(edit);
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
    final rows = <Widget>[
      SettingRow<UiSize>(
        title: Strings.uiSizeTitle,
        options: [
          SegmentOption(UiSize.normal, Strings.uiSizeNormal),
          SegmentOption(UiSize.large, Strings.uiSizeLarge),
          SegmentOption(UiSize.extraLarge, Strings.uiSizeExtraLarge),
        ],
        value: settings.uiSize,
        onChanged: (v) {
          change((s) => s.copyWith(uiSize: v));
          if (v != UiSize.normal && v.factor > settings.uiSize.factor) {
            StickyNoteToast.show(context, message: Strings.answerBigText);
          }
        },
      ),
      SettingRow<String>(
        title: Strings.groupLanguage,
        options: languages,
        value: language.value,
        onChanged: (v) => change((s) => s.copyWith(language: v)),
      ),
      const _SafeLine(),
      _Line(
        Strings.picturesPageTitle,
        Strings.picturesPageState,
        PencilDoodleKind.frame,
        AppRoutes.pictures,
      ),
      _Line(
        Strings.groupLook,
        Strings.lookState,
        PencilDoodleKind.mountain,
        AppRoutes.look,
      ),
      _Line(
        Strings.orderTitle,
        Strings.myMugsState,
        PencilDoodleKind.cup,
        AppRoutes.myMugs,
      ),
      _Line(
        Strings.sponsorsTitle,
        Strings.sponsorsState,
        PencilDoodleKind.flower,
        AppRoutes.sponsors,
      ),
      _Line(
        Strings.aboutTitle,
        Strings.aboutState,
        PencilDoodleKind.letter,
        AppRoutes.about,
      ),
    ];
    return SubPage.slivers(
      title: Strings.settingsTitle,
      slivers: [
        SliverList.separated(
          itemCount: rows.length,
          itemBuilder: (context, index) => rows[index],
          separatorBuilder: (context, index) => const PrintedRule(),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.l)),
      ],
    );
  }
}

/// A line of the contents page: a small drawing, the name, what is in it and
/// the forward mark. The drawing gives its room away when text is large.
class _Line extends StatelessWidget {
  const _Line(this.title, this.state, this.doodle, this.route);

  final String title;
  final String state;
  final PencilDoodleKind doodle;
  final String route;

  /// The side of the drawing.
  static const double _doodle = 44;

  @override
  Widget build(BuildContext context) {
    final large = UiScale.textFactorOf(context) >= BookTokens.largeTextScale;
    return NoteRow(
      title: title,
      state: state,
      leading: large ? null : PencilDoodleSticker(doodle, size: _doodle),
      arrow: true,
      onTap: () => Navigator.of(context).pushNamed(route),
    );
  }
}

/// "Keep my mugs safe": its state is the last copy, a notice that the saved
/// mugs could not be read, or that the automatic copy does not work.
class _SafeLine extends StatelessWidget {
  const _SafeLine();

  @override
  Widget build(BuildContext context) {
    final status = BackupScope.statusOf(context);
    final store = CollectionScope.storeOf(context);
    return ListenableBuilder(
      listenable: status,
      builder: (context, _) {
        final last = status.lastBackupAt;
        final problem = status.problem;
        return _Line(
          Strings.safeTitle,
          store.readOnly
              ? Strings.collectionLocked(moveFailed: store.moveFailed)
              : store.keptBadFile
              ? Strings.collectionSetAside
              : problem != null
              ? copyProblemText(problem)
              : last == null
              ? Strings.lastCopyNever
              : Strings.lastCopyOn(last),
          PencilDoodleKind.box,
          AppRoutes.safe,
        );
      },
    );
  }
}
