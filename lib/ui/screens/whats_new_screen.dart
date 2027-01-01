// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appBuildName;

import '../../data/release_note_files.dart';
import '../../l10n/l10n.dart';
import '../../logic/release_notes.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../widgets/sub_page.dart';
import 'settings/printed_panel.dart';
import 'thanks/text_card.dart';

/// What's new: the short points of each version, newest first, from the notes
/// bundled with the app, so it works offline. They are read when the page opens.
class WhatsNewScreen extends StatefulWidget {
  const WhatsNewScreen({
    super.key,
    this.load = loadReleaseNoteFiles,
    this.versionName = appBuildName,
  });

  /// Reads the notes files: their text by version.
  final Future<Map<String, String>> Function() load;

  /// The version the user has, marked in the list. Null: none is marked.
  final String? versionName;

  @override
  State<WhatsNewScreen> createState() => _WhatsNewScreenState();
}

class _WhatsNewScreenState extends State<WhatsNewScreen> {
  late Future<List<ReleaseNote>> _notes = _read();

  Future<List<ReleaseNote>> _read() async => releaseNotes(await widget.load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ReleaseNote>>(
      future: _notes,
      builder: (context, snapshot) {
        final done = snapshot.connectionState == ConnectionState.done;
        final notes = snapshot.data ?? const <ReleaseNote>[];
        return SubPage.slivers(
          title: Strings.whatsNewTitle,
          slivers: [
            if (done && (snapshot.hasError || notes.isEmpty))
              SliverList.list(
                children: [
                  TextCard(Strings.whatsNewFailed, strong: true),
                  const SizedBox(height: AppSpacing.m),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PencilButton(
                      maxLines: null,
                      label: Strings.scanRetry,
                      onPressed: () => setState(() {
                        _notes = _read();
                      }),
                    ),
                  ),
                ],
              )
            else
              SliverList.separated(
                itemCount: notes.length,
                itemBuilder: (context, i) => _Version(
                  notes[i],
                  yours: notes[i].version == widget.versionName,
                ),
                separatorBuilder: (context, i) => const PrintedRule(),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.l)),
          ],
        );
      },
    );
  }
}

/// One version: its number, whether it is the user's, and its points.
class _Version extends StatelessWidget {
  const _Version(this.note, {required this.yours});

  final ReleaseNote note;
  final bool yours;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.s,
      children: [
        TextCard(Strings.aboutVersion(note.version), strong: true),
        if (yours) TextCard(Strings.whatsNewYours),
        for (final point in note.points(L10n.language))
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.s,
            children: [
              const ExcludeSemantics(child: TextCard('\u2022')),
              Expanded(child: TextCard(point)),
            ],
          ),
      ],
    );
  }
}
