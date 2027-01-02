import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/logic/feedback.dart';

const _full = FeedbackDetails(
  version: '0.2.1 (2026)',
  android: '15',
  phone: 'Acme A&B+ #1 ?=% æøå',
  language: 'Norsk',
  textSize: 115,
);

const _bare = FeedbackDetails(language: 'English', textSize: 100);

void main() {
  test('the e-mail holds the details and only them, spaces as %20', () {
    final uri = feedbackMailUri(_full);
    expect(uri.scheme, 'mailto');
    expect(uri.path, AppConfig.contactMail);
    expect(uri.queryParameters.keys, ['subject', 'body']);
    expect(uri.queryParameters['subject'], 'Mukihylly 0.2.1 (2026)');
    expect(
      uri.queryParameters['body'],
      'Write here:\r\n\r\n\r\n\r\n'
      'About the app and phone (delete what you do not want to send):\r\n'
      'App version: 0.2.1 (2026)\r\n'
      'Android 15\r\n'
      'Phone: Acme A&B+ #1 ?=% æøå\r\n'
      'App language: Norsk\r\n'
      'Text size: 115 %',
    );
    expect('$uri', isNot(contains('+')));
    expect('$uri', isNot(contains('#')));
    expect('$uri'.length, lessThan(2000));
  });

  test('the issue fills the phone and version boxes of the form', () {
    final uri = feedbackIssueUri(_full);
    expect(uri.host, 'github.com');
    expect(uri.path, '/kxzl/mukihylly/issues/new');
    expect(uri.queryParameters, {
      'template': 'something-wrong.yml',
      'phone': 'Acme A&B+ #1 ?=% æøå, Android 15',
      'version': '0.2.1 (2026), App language: Norsk, Text size: 115 %',
    });
    expect('$uri', isNot(contains('+')));
    expect('$uri', isNot(contains('#')));
    expect('$uri'.length, lessThan(2000));
  });

  test('the e-mail takes what was written, with or without details', () {
    final uri = feedbackMailUri(_full, text: 'Broken\nhere & there');
    expect(
      uri.queryParameters['body'],
      startsWith('Broken\r\nhere & there\r\n\r\nAbout the app and phone'),
    );
    expect(uri.queryParameters['body'], endsWith('Text size: 115 %'));
    final bare = feedbackMailUri(_full, text: 'Broken', withDetails: false);
    expect(bare.queryParameters, {'subject': 'Mukihylly', 'body': 'Broken'});
  });

  test('a missing detail leaves its line and box out', () {
    final body = feedbackMailUri(_bare).queryParameters['body']!;
    expect(body, isNot(contains('App version')));
    expect(body, isNot(contains('Android')));
    expect(body, isNot(contains('Phone:')));
    expect(body, isNot(contains('null')));
    expect(feedbackMailUri(_bare).queryParameters['subject'], 'Mukihylly');
    expect(feedbackIssueUri(_bare).queryParameters, {
      'template': 'something-wrong.yml',
      'version': 'App language: English, Text size: 100 %',
    });
  });
}
