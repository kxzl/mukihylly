/// The two prefilled ways to send feedback outside the app, an e-mail and a
/// GitHub issue, and the lines about the app and phone. Here the user reads it
/// all and sends it in another app.
library;

import '../config.dart';
import '../strings.dart';

/// What is filled in about the app and the phone, and nothing else: nothing
/// about the user or their mugs. A null detail is left out.
class FeedbackDetails {
  const FeedbackDetails({
    this.version,
    this.android,
    this.phone,
    required this.language,
    required this.textSize,
  });

  /// The version and build, as in "0.2.1 (2026)".
  final String? version;

  /// The Android version, as in "15".
  final String? android;

  /// The maker and model of the phone.
  final String? phone;

  /// The app's language, by its own name.
  final String language;

  /// The size of text and buttons set in the app, in percent.
  final int textSize;
}

/// The details as the lines the user reads, in the e-mail and under the tick
/// of the form.
List<String> feedbackDetailLines(FeedbackDetails d) => [
  if (d.version case final v?) Strings.feedbackVersion(v),
  if (d.android case final v?) Strings.feedbackAndroid(v),
  if (d.phone case final v?) Strings.feedbackPhone(v),
  Strings.feedbackLanguage(d.language),
  Strings.feedbackTextSize(d.textSize),
];

/// The e-mail to [AppConfig.contactMail]: the version in the subject, room to
/// write, then the details. With [text], what the user already wrote, that is
/// the body instead of the room; without [withDetails] nothing about the app
/// or phone is in it.
Uri feedbackMailUri(
  FeedbackDetails d, {
  String? text,
  bool withDetails = true,
}) {
  final body = [
    if (text == null) ...[
      Strings.feedbackWriteHere,
      '',
      '',
    ] else
      ...text.split('\n'),
    if (withDetails) ...[
      '',
      Strings.feedbackDetailsHeading,
      ...feedbackDetailLines(d),
    ],
  ].join('\r\n');
  return Uri(
    scheme: 'mailto',
    path: AppConfig.contactMail,
    query: _query({
      'subject': ['Mukihylly', if (withDetails) ?d.version].join(' '),
      'body': body,
    }),
  );
}

/// A new issue from the public form `something-wrong.yml`, with its `phone`
/// and `version` boxes filled in. The box for what happened is left empty:
/// the user writes there.
Uri feedbackIssueUri(FeedbackDetails d) {
  final phone = [
    ?d.phone,
    if (d.android case final v?) Strings.feedbackAndroid(v),
  ].join(', ');
  final version = [
    ?d.version,
    Strings.feedbackLanguage(d.language),
    Strings.feedbackTextSize(d.textSize),
  ].join(', ');
  return Uri.parse('${AppConfig.reportUrl}/new').replace(
    query: _query({
      'template': 'something-wrong.yml',
      if (phone.isNotEmpty) 'phone': phone,
      'version': version,
    }),
  );
}

// Not `queryParameters`: that writes a space as "+", which mail apps show.
String _query(Map<String, String> values) => [
  for (final MapEntry(:key, :value) in values.entries)
    '$key=${Uri.encodeComponent(value)}',
].join('&');
