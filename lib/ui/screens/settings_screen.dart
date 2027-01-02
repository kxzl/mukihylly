// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../l10n/l10n.dart';
import '../../models/app_settings.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../backup_scope.dart';
import '../collection_scope.dart';
import '../motion/sticky_note_toast.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../ui_scale.dart';
import '../widgets/feedback_dialog.dart';
import '../widgets/sub_page.dart';
import '../widgets/toggle_mark.dart';
import 'settings/backup_actions.dart';
import 'settings/note_row.dart';
import 'settings/printed_panel.dart';
import 'settings/setting_row.dart';
import 'settings/setting_segments.dart';
import 'thanks/link_block.dart';

/// Settings, as the contents page of the book: text size and language are set
/// right here, and every other group is one line that says its state in words
/// and opens a short page (`settings/pages.dart`).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.openUrl = openInBrowser});

  /// How the feedback links open.
  final OpenUrl openUrl;

  @override
  Widget build(BuildContext context) {
    final settings = CollectionScope.of(context).settings;
    final store = CollectionScope.storeOf(context);
    // False, and a note says why, in a session that saves nothing.
    bool change(AppSettings Function(AppSettings) edit) {
      if (refuseIfReadOnly(context, store)) return false;
      store.updateSettings(edit);
      return true;
    }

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
    final rows = <Widget>[
      SettingRow<UiSize>(
        title: Strings.uiSizeTitle,
        options: [
          SegmentOption(UiSize.compact, Strings.uiSizeCompact),
          SegmentOption(UiSize.normal, Strings.uiSizeNormal),
          SegmentOption(UiSize.large, Strings.uiSizeLarge),
          SegmentOption(UiSize.extraLarge, Strings.uiSizeExtraLarge),
        ],
        value: settings.uiSize,
        onChanged: (v) {
          if (!change((s) => s.copyWith(uiSize: v))) return;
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
        AppConfig.catalogPictures
            ? Strings.picturesPageTitle
            : Strings.scenesPageTitle,
        AppConfig.catalogPictures
            ? Strings.picturesPageState
            : Strings.scenesPageState,
        PencilDoodleKind.frame,
        AppRoutes.pictures,
      ),
      _Line.action(
        Strings.feedbackTitle,
        Strings.feedbackState,
        PencilDoodleKind.letter,
        (context) => showFeedbackChoice(context, openUrl: openUrl),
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
      if (AppConfig.sponsors)
        _Line(
          Strings.sponsorsTitle,
          Strings.sponsorsState,
          PencilDoodleKind.flower,
          AppRoutes.sponsors,
        ),
      _Line(
        Strings.aboutTitle,
        Strings.aboutState,
        PencilDoodleKind.book,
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
  const _Line(this.title, this.state, this.doodle, String this.route)
    : action = null;

  /// A line that asks something here instead of opening a page.
  const _Line.action(this.title, this.state, this.doodle, this.action)
    : route = null;

  final String title;
  final String state;
  final PencilDoodleKind doodle;
  final String? route;
  final void Function(BuildContext context)? action;

  /// The side of the drawing.
  static const double _doodle = 44;

  @override
  Widget build(BuildContext context) {
    final large = UiScale.textFactorOf(context) >= BookTokens.largeTextScale;
    return NoteRow(
      title: title,
      state: state,
      leading: large ? null : PencilDoodleSticker(doodle, size: _doodle),
      onTap: () => switch (route) {
        final route? => Navigator.of(context).pushNamed(route),
        null => action!(context),
      },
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
    // A copy brought back, or an Undo, changes what is said here.
    CollectionScope.of(context);
    final store = CollectionScope.storeOf(context);
    return ListenableBuilder(
      listenable: status,
      builder: (context, _) {
        final last = status.lastBackupAt;
        final problem = status.problem;
        // A failing copy is told also when the saved mugs could not be read.
        final notices = [
          if (store.staysReadOnly)
            Strings.collectionLocked(moveFailed: store.moveFailed)
          else if (store.keptBadFile)
            Strings.collectionSetAside,
          if (problem != null) copyProblemText(problem),
        ];
        return _Line(
          Strings.safeTitle,
          notices.isNotEmpty
              ? notices.join('\n')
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
