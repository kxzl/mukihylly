/// The two prefilled ways to send feedback: an e-mail and a GitHub issue.
/// Nothing is sent by the app; the user reads it all and sends it.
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

/// The e-mail to [AppConfig.contactMail]: the version in the subject, room to
/// write, then the details.
Uri feedbackMailUri(FeedbackDetails d) {
  final body = [
    Strings.feedbackWriteHere,
    '',
    '',
    '',
    Strings.feedbackDetailsHeading,
    if (d.version case final v?) Strings.feedbackVersion(v),
    if (d.android case final v?) Strings.feedbackAndroid(v),
    if (d.phone case final v?) Strings.feedbackPhone(v),
    Strings.feedbackLanguage(d.language),
    Strings.feedbackTextSize(d.textSize),
  ].join('\r\n');
  return Uri(
    scheme: 'mailto',
    path: AppConfig.contactMail,
    query: _query({
      'subject': ['Mukihylly', ?d.version].join(' '),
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
