// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appBuildName, appBuildNumber;

import '../../config.dart';
import '../../data/phone_settings.dart';
import '../../l10n/l10n.dart';
import '../../logic/feedback.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../pencil/pencil.dart';
import '../screens/thanks/link_block.dart';
import '../ui_scale.dart';

/// Asks how to send feedback: by e-mail or on GitHub. Each choice shows its
/// address as selectable text, as the links on About do, so it can be copied
/// when no app opens it.
Future<void> showFeedbackChoice(
  BuildContext context, {
  OpenUrl openUrl = openInBrowser,
  String? versionName = appBuildName,
  String? versionNumber = appBuildNumber,
}) async {
  // Read before the wait, while [context] is surely there.
  final textSize = (UiScale.factorOf(context) * 100).round();
  final device = await readPhoneModel();
  if (!context.mounted) return;
  final details = FeedbackDetails(
    version: versionName == null
        ? null
        : [
            versionName,
            if (versionNumber != null) '($versionNumber)',
          ].join(' '),
    android: device.android,
    phone: device.phone,
    language: switch (L10n.language) {
      'nb' => Strings.languageNorwegian,
      'fi' => Strings.languageFinnish,
      'sv' => Strings.languageSwedish,
      _ => Strings.languageEnglish,
    },
    textSize: textSize,
  );
  await showPencilDialog<void>(
    context,
    builder: (context) => PencilNoteDialog(
      title: Strings.feedbackTitle,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Choice(
            key: const ValueKey('feedback-mail'),
            label: Strings.feedbackByMail,
            line: Strings.feedbackByMailLine,
            address: AppConfig.contactMail,
            onPressed: () => openUrl(feedbackMailUri(details)),
          ),
          const SizedBox(height: AppSpacing.m),
          _Choice(
            key: const ValueKey('feedback-github'),
            label: Strings.feedbackOnGitHub,
            line: Strings.feedbackOnGitHubLine,
            address: AppConfig.reportUrl,
            index: 1,
            onPressed: () => openUrl(feedbackIssueUri(details)),
          ),
        ],
      ),
      actions: [
        PencilButton(
          label: Strings.captureClose,
          primary: false,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.line,
    required this.address,
    required this.onPressed,
    this.index = 0,
  });

  final String label;
  final String line;
  final String address;
  final VoidCallback onPressed;
  final int index;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PencilButton(
        maxLines: null,
        primary: false,
        index: index,
        label: label,
        onPressed: onPressed,
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(line),
      SelectableText(address),
    ],
  );
}
