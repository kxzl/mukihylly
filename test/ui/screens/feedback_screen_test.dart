import 'dart:async';
import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/app.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/data/outbox.dart';
import 'package:mukihylly/data/phone_settings.dart';
import 'package:mukihylly/data/relay_client.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/feedback.dart';
import 'package:mukihylly/logic/relay_code.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/drafts.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/routes.dart';
import 'package:mukihylly/ui/screens/feedback_screen.dart';
import 'package:mukihylly/ui/ui_scale.dart';

import '../../helpers/a11y.dart';
import '../../helpers/bundled_fonts.dart';
import '../../helpers/fake_catalog.dart';
import '../../helpers/fake_outbox.dart';
import '../../helpers/wait_for.dart';

final _relay = Uri.parse('https://relay.example');

Finder _box(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextField),
);
final _textBox = _box('feedback-text');
final _emailBox = _box('feedback-email');
const _send = ValueKey('feedback-send');
const _mail = ValueKey('feedback-mail-instead');
const _tick = ValueKey('feedback-details');
const _delete = ValueKey('feedback-delete');
const _undo = ValueKey('feedback-undo');
const _copy = ValueKey('feedback-copy');

void _answerPhone(WidgetTester tester) {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    phoneSettingsChannel,
    (call) async => call.method == 'phoneModel'
        ? {'android': '15', 'maker': 'Acme', 'model': 'One'}
        : null,
  );
  addTearDown(
    () => messenger.setMockMethodCallHandler(phoneSettingsChannel, null),
  );
}

List<Uri> _opened = [];

Future<void> _open(
  WidgetTester tester,
  Outbox outbox, {
  Size size = const Size(360, 1600),
  UiSize uiSize = UiSize.normal,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _answerPhone(tester);
  _opened = [];
  await tester.pumpWidget(
    MaterialApp(
      // A new page each time, as when it is opened again.
      key: UniqueKey(),
      theme: AppTheme.light,
      builder: (context, child) => UiScaleZoom(size: uiSize, child: child!),
      home: FeedbackScreen(
        outbox: outbox,
        openUrl: (url) async => _opened.add(url),
        versionName: '0.3.0',
        versionNumber: '2029',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _close(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pump();
}

Future<void> _type(WidgetTester tester, Finder box, String text) async {
  await tester.ensureVisible(box);
  await tester.enterText(box, text);
  await tester.pump();
}

String _value(WidgetTester tester, Finder box) =>
    tester.widget<TextField>(box).controller!.text;

bool _shows(String text) => find.text(text).evaluate().isNotEmpty;

void main() {
  setUpAll(loadBundledFonts);
  setUp(() => AppConfig.debugRelayUrl = _relay);
  tearDown(() {
    AppConfig.debugRelayUrl = null;
    FeedbackScreen.debugOutbox = null;
    L10n.setLanguage('en');
  });

  group('the choice', () {
    Future<void> choose(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(360, 1200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      _answerPhone(tester);
      await tester.pumpWidget(
        MukihyllyApp(
          repository: fakeRepository(catalog: sampleCatalog()),
          collection: fakeCollection(),
        ),
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(AppRoutes.settings);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(Strings.feedbackTitle),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(Strings.feedbackTitle));
      await tester.pumpAndSettle();
    }

    testWidgets('has no form in a build without a relay', (tester) async {
      AppConfig.debugRelayUrl = null;
      await choose(tester);
      expect(find.text(Strings.feedbackByMail), findsOneWidget);
      expect(find.text(Strings.feedbackInApp), findsNothing);
      expect(
        AppRoutes.onGenerateRoute(
          const RouteSettings(name: AppRoutes.feedback),
        ),
        isNull,
      );
    });

    testWidgets('opens the form first, and sends nothing', (tester) async {
      final outbox = FakeOutbox();
      FeedbackScreen.debugOutbox = outbox;
      await choose(tester);
      expect(
        tester.getTopLeft(find.text(Strings.feedbackInApp)).dy,
        lessThan(tester.getTopLeft(find.text(Strings.feedbackByMail)).dy),
      );
      await tester.tap(find.text(Strings.feedbackInApp));
      await tester.pumpAndSettle();
      expect(find.byType(FeedbackScreen), findsOneWidget);
      expect(find.text(Strings.feedbackByMail), findsNothing);
      expect(outbox.sends, isEmpty);
    });
  });

  group('with a real outbox', () {
    late Directory dir;
    late List<Map<String, Object?>> posts;
    late Future<http.Response> Function(Map<String, Object?>) reply;
    Outbox outbox() => Outbox(
      support: () async => dir,
      relay: RelayClient(
        base: _relay,
        client: MockClient((request) {
          final body = jsonDecode(request.body) as Map<String, Object?>;
          posts.add(body);
          return reply(body);
        }),
      ),
    );
    File draft() => File('${dir.path}/outbox/report.json');

    setUp(() {
      dir = Directory.systemTemp.createTempSync('feedback-form');
      posts = [];
      reply = (body) async => http.Response(
        jsonEncode({'ok': true, 'code': relayCode(body['id']! as String)}),
        200,
      );
    });
    tearDown(() => dir.deleteSync(recursive: true));

    testWidgets('sends what is shown, field by field', (tester) async {
      await _open(tester, outbox());
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await tester.tap(find.text(Strings.feedbackFormIdea));
      await _type(tester, _textBox, 'Line one\nLine two');
      await _type(tester, _emailBox, ' a@b.example ');
      const shown = FeedbackDetails(
        version: '0.3.0 (2029)',
        android: '15',
        phone: 'Acme One',
        language: 'English',
        textSize: 100,
      );
      expect(find.text(feedbackDetailLines(shown).join('\n')), findsOneWidget);
      expect(posts, isEmpty);

      await _tap(tester, _send);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormSent));
      final body = posts.single;
      final id = body.remove('id')! as String;
      expect(body, {
        'kind': 'idea',
        'text': 'Line one\nLine two',
        'email': 'a@b.example',
        'details': {
          'version': '0.3.0 (2029)',
          'android': '15',
          'phone': 'Acme One',
          'language': 'English',
          'textSize': '100%',
        },
      });
      expect(find.text(relayCode(id)), findsOneWidget);
      // The autosave that was waiting does not bring the draft back.
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(letItNotHappen);
      expect(draft().existsSync(), isFalse);
      await _close(tester);
      await tester.runAsync(letItNotHappen);
      expect(draft().existsSync(), isFalse);
    });

    testWidgets('sends no details with the tick off', (tester) async {
      await _open(tester, outbox());
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await _type(tester, _textBox, 'Hello');
      await _tap(tester, _tick);
      expect(find.textContaining('Acme One'), findsNothing);
      await _tap(tester, _send);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormSent));
      expect(posts.single.keys, unorderedEquals(['id', 'kind', 'text']));
    });

    testWidgets('keeps the text when the page is left, until it is deleted', (
      tester,
    ) async {
      await _open(tester, outbox());
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await tester.tap(find.text(Strings.feedbackFormIdea));
      await _type(tester, _textBox, 'Half a thought');
      await _type(tester, _emailBox, 'a@b');
      await _tap(tester, _tick);
      await _close(tester);
      await pumpUntil(tester, () => draft().existsSync());
      // Another outbox: as after the app was killed.
      await _open(tester, outbox());
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      expect(_value(tester, _textBox), 'Half a thought');
      expect(_value(tester, _emailBox), 'a@b');
      expect(find.textContaining('Acme One'), findsNothing);

      await _tap(tester, _delete);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormDeleted));
      expect(draft().existsSync(), isFalse);
      expect(_value(tester, _textBox), '');
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(letItNotHappen);
      expect(draft().existsSync(), isFalse);
      expect(posts, isEmpty);
    });

    testWidgets('no network: no answer, and no code', (tester) async {
      final offline = Outbox(
        support: () async => dir,
        relay: RelayClient(
          base: _relay,
          client: MockClient.streaming(
            (_, _) async => throw http.ClientException('no network'),
          ),
        ),
      );
      await _open(tester, offline);
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await _type(tester, _textBox, 'Hello');
      await _tap(tester, _send);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormNoAnswer));
      expect(find.text(Strings.feedbackFormLater), findsNothing);
      expect(find.textContaining('If it did reach us'), findsNothing);
      expect(draft().existsSync(), isTrue);
    });

    testWidgets('a lost answer shows the code; an edit is a new send', (
      tester,
    ) async {
      reply = (_) async => throw http.ClientException('broke off');
      await _open(tester, outbox());
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await _type(tester, _textBox, 'Hello');
      await _tap(tester, _send);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormNoAnswer));
      final first = posts.single['id']! as String;
      expect(
        find.text(Strings.feedbackFormMaybeSent(relayCode(first))),
        findsOneWidget,
      );
      await _type(tester, _textBox, 'Hello again');
      expect(find.textContaining(relayCode(first)), findsNothing);
      await _tap(tester, _send);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormNoAnswer));
      expect(posts, hasLength(2));
      expect(posts.last['id'], isNot(first));
      expect(posts.last['text'], 'Hello again');
    });

    testWidgets('after a lost answer the draft can be deleted', (tester) async {
      reply = (_) async => throw http.ClientException('broke off');
      await _open(tester, outbox());
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await _type(tester, _textBox, 'Hello');
      await _tap(tester, _send);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormNoAnswer));
      await _tap(tester, _delete);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormDeleted));
      expect(draft().existsSync(), isFalse);
      await tester.pump(const Duration(seconds: 2));
      await _close(tester);
      await tester.runAsync(letItNotHappen);
      expect(draft().existsSync(), isFalse);
      expect(posts, hasLength(1));
    });

    testWidgets('an app killed after the answer still shows the code, once', (
      tester,
    ) async {
      await _open(tester, outbox());
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await _type(tester, _textBox, 'Private words');
      await _type(tester, _emailBox, 'a@b.example');
      await _tap(tester, _send);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormSent));
      final code = relayCode(posts.single['id']! as String);
      // The phone as it is now: a killed page is never closed.
      final kept = File('${dir.path}/outbox/sent.json').readAsStringSync();
      expect(jsonDecode(kept), {'v': 1, 'code': code, 'sent': isA<String>()});
      await _close(tester);
      await tester.runAsync(letItNotHappen);
      File('${dir.path}/outbox/sent.json').writeAsStringSync(kept);

      await _open(tester, outbox());
      await pumpUntil(tester, () => _shows(code));
      expect(find.text(Strings.feedbackFormLastCode), findsOneWidget);
      expect(_value(tester, _textBox), '');
      await _close(tester);
      await pumpUntil(
        tester,
        () => !File('${dir.path}/outbox/sent.json').existsSync(),
      );
    });

    testWidgets('never shows what an answer says', (tester) async {
      reply = (_) async =>
          http.Response('{"ok":false,"error":"secret words"}', 500);
      await _open(tester, outbox());
      await pumpUntil(tester, () => _textBox.evaluate().isNotEmpty);
      await _type(tester, _textBox, 'Hello');
      await _tap(tester, _send);
      await pumpUntil(tester, () => _shows(Strings.feedbackFormLater));
      expect(find.textContaining('secret words'), findsNothing);
      expect(draft().existsSync(), isTrue);
    });
  });

  testWidgets('saves a pause after the last key', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'a');
    await tester.pump(const Duration(milliseconds: 400));
    await _type(tester, _textBox, 'ab');
    await tester.pump(const Duration(milliseconds: 400));
    expect(outbox.saves, isEmpty);
    await tester.pump(const Duration(milliseconds: 100));
    expect(outbox.saves.single.text, 'ab');
  });

  testWidgets('saves at once when the app is put away', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'a');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(outbox.saves.single.text, 'a');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('says when the phone cannot save', (tester) async {
    final outbox = FakeOutbox()..full = true;
    await _open(tester, outbox);
    await _type(tester, _textBox, 'a');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(Strings.feedbackFormUnsaved), findsOneWidget);
    outbox.full = false;
    await _type(tester, _textBox, 'ab');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(Strings.feedbackFormUnsaved), findsNothing);
  });

  testWidgets('a deleted draft can be brought back', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    expect(find.byKey(_delete), findsNothing);
    await _type(tester, _textBox, 'Oops');
    await _tap(tester, _delete);
    // At once: the save that was waiting is dropped.
    await tester.pump(const Duration(seconds: 1));
    expect(outbox.draft, isNull);
    expect(outbox.saves, isEmpty);
    expect(find.text(Strings.feedbackFormDeleted), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    await _tap(tester, _undo);
    await tester.pump(const Duration(seconds: 1));
    expect(_value(tester, _textBox), 'Oops');
    expect(outbox.draft!.content.text, 'Oops');
    expect(find.byKey(_undo), findsNothing);
  });

  group('limits', () {
    testWidgets('no text, no send', (tester) async {
      final outbox = FakeOutbox();
      await _open(tester, outbox);
      expect(find.text(Strings.feedbackFormNeedText), findsOneWidget);
      await _type(tester, _textBox, '  \n ');
      await _tap(tester, _send);
      expect(outbox.sends, isEmpty);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('the text is counted in code points, and kept', (tester) async {
      final outbox = FakeOutbox();
      await _open(tester, outbox);
      // One letter to the eye, two code points.
      const flag = '\u{1F1F3}\u{1F1F4}';
      await _type(tester, _textBox, flag * (maxReportText ~/ 2));
      expect(
        find.text(Strings.feedbackFormCount(maxReportText, maxReportText)),
        findsOneWidget,
      );
      expect(find.byKey(_mail), findsNothing);
      await _type(tester, _textBox, '${flag * (maxReportText ~/ 2)}x');
      expect(
        find.text(
          Strings.feedbackFormTooLong(maxReportText + 1, maxReportText),
        ),
        findsOneWidget,
      );
      expect(_value(tester, _textBox).runes.length, maxReportText + 1);
      await _tap(tester, _send);
      expect(outbox.sends, isEmpty);
      expect(find.byKey(_mail), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('an address the relay would refuse stops Send', (tester) async {
      final outbox = FakeOutbox();
      await _open(tester, outbox);
      await _type(tester, _textBox, 'Hello');
      await _type(tester, _emailBox, 'not an address');
      // Not while it is being typed.
      expect(find.text(Strings.feedbackFormBadEmail), findsNothing);
      // The first tap leaves the box, which says why.
      await _tap(tester, _send);
      expect(find.text(Strings.feedbackFormBadEmail), findsOneWidget);
      await _tap(tester, _send);
      expect(outbox.sends, isEmpty);
      await _type(tester, _emailBox, '');
      await _tap(tester, _send);
      expect(outbox.sends.single.$1.email, '');
      outbox.answer.complete(const RelaySent('AAAA-BBBB'));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('the code can be copied', (tester) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text']);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Hello');
    await _tap(tester, _send);
    expect(find.text(Strings.feedbackFormSending), findsOneWidget);
    expect(tester.widget<TextField>(_textBox).readOnly, isTrue);
    expect(find.byKey(_delete), findsNothing);
    outbox.answer.complete(const RelaySent('K7M2-4QXD'));
    await tester.pumpAndSettle();
    expect(find.text('K7M2-4QXD'), findsOneWidget);
    expect(find.text(Strings.feedbackFormKeep), findsOneWidget);
    await _tap(tester, _copy);
    expect(copied, ['K7M2-4QXD']);
    expect(find.text(Strings.feedbackFormCopied), findsOneWidget);
    await _close(tester);
    expect(outbox.saves, isEmpty);
  });

  final failures = {
    RelayProblem.later: () => Strings.feedbackFormLater,
    RelayProblem.noAnswer: () => Strings.feedbackFormNoAnswer,
    RelayProblem.full: () => Strings.feedbackFormFull,
    RelayProblem.bad: () => Strings.feedbackFormRefused,
    RelayProblem.notSaved: () => Strings.feedbackFormNotSaved,
  };
  for (final MapEntry(key: problem, value: message) in failures.entries) {
    testWidgets('${problem.name} keeps the text and offers e-mail with it', (
      tester,
    ) async {
      final outbox = FakeOutbox();
      await _open(tester, outbox);
      await _type(tester, _textBox, 'It broke\nhere');
      await _tap(tester, _send);
      outbox.answer.complete(RelayNotSent(problem));
      await tester.pumpAndSettle();
      expect(find.text(message()), findsOneWidget);
      expect(_value(tester, _textBox), 'It broke\nhere');
      expect(
        find.byKey(_send),
        problem == RelayProblem.bad ? findsNothing : findsOneWidget,
      );
      await _tap(tester, _mail);
      expect(_opened.single.scheme, 'mailto');
      expect(
        _opened.single.queryParameters['body'],
        allOf(startsWith('It broke\r\nhere'), contains('Phone: Acme One')),
      );
      // A change brings Send back.
      await _type(tester, _textBox, 'It broke there');
      expect(find.text(message()), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(_send),
          matching: find.text(Strings.feedbackFormSend),
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('a refused draft says so when the page opens', (tester) async {
    final outbox = FakeOutbox(
      draft: ReportDraft(
        id: 'id',
        content: const ReportContent(kind: ReportKind.idea, text: 'No'),
        edited: DateTime(2027),
        refused: true,
      ),
    );
    await _open(tester, outbox);
    expect(find.text(Strings.feedbackFormRefused), findsOneWidget);
    expect(find.byKey(_send), findsNothing);
    expect(find.byKey(_mail), findsOneWidget);
    expect(find.byKey(_delete), findsOneWidget);
  });

  testWidgets('a page left while sending does not send twice', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Hello');
    await _tap(tester, _send);
    await _close(tester);
    await _open(tester, outbox);
    expect(find.text(Strings.feedbackFormSending), findsOneWidget);
    await _tap(tester, _send);
    expect(outbox.sends, hasLength(1));
    outbox.answer.complete(const RelaySent('AAAA-BBBB'));
    await tester.pumpAndSettle();
    expect(find.text('AAAA-BBBB'), findsOneWidget);
  });

  testWidgets('an answer that came while away is shown once', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Hello');
    await _tap(tester, _send);
    await _close(tester);
    outbox.answer.complete(const RelaySent('AAAA-BBBB'));
    await tester.pump();
    await _open(tester, outbox);
    expect(find.text('AAAA-BBBB'), findsOneWidget);
    await _close(tester);
    await _open(tester, outbox);
    expect(find.text('AAAA-BBBB'), findsNothing);
    expect(_value(tester, _textBox), '');
  });

  testWidgets('a full phone at Send: the draft is saved when there is room', (
    tester,
  ) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Do not lose me');
    outbox.full = true;
    await _tap(tester, _send);
    await tester.pumpAndSettle();
    expect(find.text(Strings.feedbackFormNotSaved), findsOneWidget);
    expect(find.text(Strings.feedbackFormUnsaved), findsOneWidget);
    expect(outbox.draft, isNull);
    outbox.full = false;
    await _close(tester);
    await tester.pump();
    expect(outbox.draft!.content.text, 'Do not lose me');
  });

  testWidgets('an answer as the page slides out is kept for the next one', (
    tester,
  ) async {
    final outbox = FakeOutbox();
    tester.view
      ..physicalSize = const Size(360, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    _answerPhone(tester);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const SizedBox()),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => FeedbackScreen(outbox: outbox)),
      ),
    );
    await tester.pumpAndSettle();
    await _type(tester, _textBox, 'Hello');
    await _tap(tester, _send);
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FeedbackScreen), findsOneWidget);
    outbox.answer.complete(const RelaySent('AAAA-BBBB'));
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackScreen), findsNothing);
    expect(outbox.code, 'AAAA-BBBB');
    await _open(tester, outbox);
    expect(find.text(Strings.feedbackFormSent), findsOneWidget);
    expect(find.text('AAAA-BBBB'), findsOneWidget);
    await _close(tester);
    expect(outbox.code, isNull);
  });

  testWidgets('two taps in one frame send once', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Hello');
    await tester.ensureVisible(find.byKey(_send));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_send));
    await tester.tap(find.byKey(_send));
    await tester.pump();
    expect(outbox.sends, hasLength(1));
    outbox.answer.complete(const RelaySent('AAAA-BBBB'));
    await tester.pumpAndSettle();
  });

  testWidgets('what is read out does not change at each key', (tester) async {
    final handle = tester.ensureSemantics();
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    bool live(String text) {
      SemanticsNode? node = tester.getSemantics(find.text(text));
      while (node != null) {
        if (node.flagsCollection.isLiveRegion) return true;
        node = node.parent;
      }
      return false;
    }

    await _type(tester, _textBox, 'x' * (maxReportText - 1));
    expect(
      live(Strings.feedbackFormCount(maxReportText - 1, maxReportText)),
      isFalse,
    );
    await _type(tester, _textBox, 'x' * (maxReportText + 1));
    expect(
      live(Strings.feedbackFormTooLong(maxReportText + 1, maxReportText)),
      isFalse,
    );
    await _type(tester, _textBox, 'Hello');
    await _type(tester, _emailBox, 'a@');
    expect(find.text(Strings.feedbackFormBadEmail), findsNothing);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    expect(live(Strings.feedbackFormBadEmail), isTrue);
    await tester.pump(const Duration(seconds: 1));
    handle.dispose();
  });

  testWidgets('only typing takes the Undo away', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Oops');
    await _tap(tester, _delete);
    await tester.tap(find.text(Strings.feedbackFormProblem));
    await tester.pump();
    expect(find.byKey(_undo), findsOneWidget);
    await _tap(tester, _tick);
    expect(find.byKey(_undo), findsOneWidget);
    await tester.tap(find.text(Strings.feedbackFormIdea));
    await tester.pump();
    expect(find.byKey(_undo), findsOneWidget);
    await _type(tester, _textBox, 'New');
    expect(find.byKey(_undo), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a tap on the choice that is on keeps a refusal', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Hello');
    await _tap(tester, _send);
    outbox.answer.complete(const RelayNotSent(RelayProblem.bad));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.feedbackFormProblem));
    await tester.pump();
    expect(find.text(Strings.feedbackFormRefused), findsOneWidget);
    expect(find.byKey(_send), findsNothing);
  });

  testWidgets('says deleted only when the draft is gone', (tester) async {
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Stays');
    outbox.stuck = true;
    await _tap(tester, _delete);
    await tester.pumpAndSettle();
    expect(find.text(Strings.feedbackFormDeleted), findsNothing);
    expect(find.text(Strings.feedbackFormNotDeleted), findsOneWidget);
    expect(_value(tester, _textBox), 'Stays');
    expect(outbox.draft!.content.text, 'Stays');
    outbox.stuck = false;
    await _tap(tester, _delete);
    await tester.pumpAndSettle();
    expect(find.text(Strings.feedbackFormDeleted), findsOneWidget);
    expect(find.text(Strings.feedbackFormNotDeleted), findsNothing);
  });

  testWidgets('a failed, a sent and a deleted page are readable', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final outbox = FakeOutbox();
    await _open(tester, outbox);
    await _type(tester, _textBox, 'Hello');
    await _tap(tester, _send);
    outbox.answer.complete(
      const RelayNotSent(RelayProblem.noAnswer, reachedCode: 'AAAA-BBBB'),
    );
    await tester.pumpAndSettle();
    await expectAccessible(tester);
    await _tap(tester, _delete);
    await tester.pumpAndSettle();
    await expectAccessible(tester);
    await _tap(tester, _undo);
    outbox.answer = Completer();
    await _tap(tester, _send);
    outbox.answer.complete(const RelaySent('K7M2-4QXD'));
    await tester.pumpAndSettle();
    // No contrast here: in a test the book page leaves the semantics boxes of
    // the thanks 76 dp above the text, so the check reads bare paper.
    await expectAccessible(tester, contrast: false);
    // The code kept from last time, over the form.
    await _close(tester);
    outbox.code = 'K7M2-4QXD';
    await _open(tester, outbox);
    // As above: the code's heading is at the top too.
    await expectAccessible(tester, contrast: false);
    handle.dispose();
  });

  testWidgets('says who reads it, with a way to the privacy page', (
    tester,
  ) async {
    await _open(tester, FakeOutbox());
    expect(find.textContaining(Strings.feedbackFormAi), findsOneWidget);
    await tester.ensureVisible(find.text(Strings.feedbackFormPrivacy));
    await tester.tap(find.text(Strings.feedbackFormPrivacy));
    expect(_opened, [Uri.parse(AppConfig.privacyUrl)]);
  });

  testWidgets('tick and boxes are said by a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester, FakeOutbox());
    expect(
      tester.getSemantics(find.byKey(_tick)),
      isSemantics(
        label: Strings.feedbackFormDetails,
        hasCheckedState: true,
        isChecked: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(_textBox),
      isSemantics(label: Strings.feedbackFormText, isTextField: true),
    );
    await expectAccessible(tester, contrast: false);
    handle.dispose();
  });

  for (final language in ['en', 'nb', 'fi', 'sv']) {
    for (final uiSize in [UiSize.compact, UiSize.extraLarge]) {
      testWidgets('fits 360 dp with a keyboard, ${uiSize.name}, $language', (
        tester,
      ) async {
        L10n.setLanguage(language);
        final outbox = FakeOutbox();
        await _open(tester, outbox, size: const Size(360, 640), uiSize: uiSize);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await _type(tester, _textBox, 'x' * (maxReportText + 1));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await _type(tester, _textBox, 'Hello');
        await _type(tester, _emailBox, 'a@b.example');
        await _tap(tester, _send);
        outbox.answer.complete(const RelayNotSent(RelayProblem.full));
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(_mail));
        expect(tester.takeException(), isNull);
        outbox.answer = Completer();
        await _tap(tester, _send);
        outbox.answer.complete(const RelaySent('K7M2-4QXD'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(_copy));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
