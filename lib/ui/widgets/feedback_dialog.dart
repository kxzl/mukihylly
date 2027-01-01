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
import '../routes.dart';
import '../screens/thanks/link_block.dart';
import '../ui_scale.dart';

/// The details that go with a report, with the app's language and text size as
/// they are. Each is cut to what the relay takes, so the form shows what it
/// sends.
FeedbackDetails feedbackDetails({
  required ({String? android, String? phone}) device,
  required int textSize,
  String? versionName = appBuildName,
  String? versionNumber = appBuildNumber,
}) {
  String? short(String? s) =>
      s == null ? null : String.fromCharCodes(s.runes.take(80));
  return FeedbackDetails(
    version: short(
      versionName == null
          ? null
          : [
              versionName,
              if (versionNumber != null) '($versionNumber)',
            ].join(' '),
    ),
    android: short(device.android),
    phone: short(device.phone),
    language: switch (L10n.language) {
      'nb' => Strings.languageNorwegian,
      'fi' => Strings.languageFinnish,
      'sv' => Strings.languageSwedish,
      _ => Strings.languageEnglish,
    },
    textSize: textSize,
  );
}

/// Asks how to send feedback: in the app (in a build with a relay), by e-mail
/// or on GitHub. The last two show their address as selectable text, as the
/// links on About do, so it can be copied when no app opens it.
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
  final details = feedbackDetails(
    device: device,
    textSize: textSize,
    versionName: versionName,
    versionNumber: versionNumber,
  );
  final inApp = AppConfig.relayUrl != null;
  await showPencilDialog<void>(
    context,
    builder: (context) => PencilNoteDialog(
      title: Strings.feedbackTitle,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (inApp) ...[
            _Choice(
              key: const ValueKey('feedback-app'),
              label: Strings.feedbackInApp,
              line: Strings.feedbackByMailLine,
              primary: true,
              onPressed: () {
                final navigator = Navigator.of(context);
                navigator.pop();
                navigator.pushNamed(AppRoutes.feedback);
              },
            ),
            const SizedBox(height: AppSpacing.m),
          ],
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
    this.address,
    required this.onPressed,
    this.index = 0,
    this.primary = false,
  });

  final String label;
  final String line;
  final String? address;
  final bool primary;
  final VoidCallback onPressed;
  final int index;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      PencilButton(
        maxLines: null,
        primary: primary,
        index: index,
        label: label,
        onPressed: onPressed,
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(line),
      if (address case final a?) SelectableText(a),
    ],
  );
}
