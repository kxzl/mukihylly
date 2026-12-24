// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/data/phone_settings.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/widgets/download_block.dart';

import '../../helpers/answers.dart';

/// One tap downloads; only a connection that may cost money asks first.
void main() {
  const get = ValueKey('x-get');
  late int downloads;
  late int asked;

  setUp(() {
    downloads = 0;
    asked = 0;
  });

  /// The phone answers [answer]; with [silent] it has no such call.
  void phone(WidgetTester tester, Object? answer, {bool silent = false}) {
    debugAsksPhoneAboutNetwork = true;
    addTearDown(() => debugAsksPhoneAboutNetwork = null);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      phoneSettingsChannel,
      (call) async {
        expect(call.method, 'isActiveNetworkMetered');
        asked++;
        if (silent) throw MissingPluginException();
        if (answer is Exception) throw answer;
        return answer;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        phoneSettingsChannel,
        null,
      ),
    );
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: DownloadBlock(
            id: 'x',
            downloading: false,
            percent: null,
            onStop: () {},
            get: 'Get it',
            bytes: 4600000,
            onGet: () => downloads++,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(get));
    await tester.pumpAndSettle();
  }

  testWidgets('a connection that may cost money asks, with the size', (
    tester,
  ) async {
    phone(tester, true);
    await pump(tester);

    expect(downloads, 0);
    expect(find.text(Strings.meteredAsk('4.6 MB')), findsOneWidget);
    expectAnswers(
      tester,
      red: Strings.meteredYes,
      white: Strings.meteredNo,
      no: Strings.meteredNo,
    );
    await tester.tap(find.text(Strings.meteredNo));
    await tester.pumpAndSettle();
    expect(downloads, 0);

    await tester.tap(find.byKey(get));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Strings.meteredYes));
    await tester.pumpAndSettle();
    expect(downloads, 1);
    expect(asked, 2);
  });

  for (final (name, answer, silent) in [
    ('a free one', false, false),
    ('unknown', null, false),
    ('an error', PlatformException(code: 'x'), false),
    ('no such call', null, true),
  ]) {
    testWidgets('$name: starts at once', (tester) async {
      phone(tester, answer, silent: silent);
      await pump(tester);
      expect(find.byType(PencilNoteDialog), findsNothing);
      expect(downloads, 1);
      expect(asked, 1);
    });
  }

  testWidgets('a button with no line limit is never cut to one line', (
    tester,
  ) async {
    const long = 'Words and words and words and words and words and words';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SizedBox(
            width: 200,
            child: PencilButton(maxLines: null, label: long, onPressed: () {}),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(find.text(long));
    expect(paragraph.size.height, greaterThan(40));
    expect(tester.widget<Text>(find.text(long)).overflow, isNull);
  });
}
