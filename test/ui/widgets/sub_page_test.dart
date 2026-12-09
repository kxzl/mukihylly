// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/widgets/coming_later.dart';
import 'package:mukihylly/ui/widgets/sub_page.dart';

Future<void> pump(
  WidgetTester tester,
  Widget home, {
  double textScale = 1,
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  );
}

void main() {
  testWidgets('a SubPage has the back sticker, the sign and the body', (
    tester,
  ) async {
    await pump(tester, const SubPage(title: 'Sub', body: Text('inside')));

    expect(find.text('inside'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is PencilSignTitle && w.text == 'Sub'),
      findsOneWidget,
    );
    final back = find.byWidgetPredicate(
      (w) => w is PencilStickerButton && w.label == Strings.back,
    );
    expect(back, findsOneWidget);
    expect(find.byTooltip(Strings.back), findsOneWidget);
    expect(tester.getSize(back).shortestSide, greaterThanOrEqualTo(44));
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a long title wraps and does not overflow (scale $scale)', (
      tester,
    ) async {
      await pump(
        tester,
        const SubPage(
          title: 'Innstillinger og mer om Mukihylly',
          body: SizedBox(),
        ),
        textScale: scale,
      );

      expect(tester.takeException(), isNull);
      final sign = tester.getRect(find.byType(PencilSignTitle));
      expect(sign.left, greaterThanOrEqualTo(0));
      expect(sign.right, lessThanOrEqualTo(360));
    });
  }

  testWidgets('a six-word title at text scale 2.0 on 360 dp keeps the sign '
      'short and the page whole', (tester) async {
    final semantics = tester.ensureSemantics();
    const name = 'Little Lighthouse on the Northern Shore';
    await pump(
      tester,
      const SubPage(title: name, body: Text('inside')),
      textScale: 2,
    );
    expect(tester.takeException(), isNull, reason: 'no overflow');
    final sign = tester.getRect(find.byType(PencilSignTitle));
    expect(sign.left, greaterThanOrEqualTo(0));
    expect(sign.right, lessThanOrEqualTo(360));
    expect(sign.height, lessThan(170), reason: 'clamped, two lines');
    expect(find.text('inside'), findsOneWidget);
    // A screen reader still gets the whole title.
    expect(find.bySemanticsLabel(name), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('ComingLaterBody says so on one card', (tester) async {
    await pump(tester, const Scaffold(body: ComingLaterBody(intro: 'Soon')));

    expect(find.byType(PencilCard), findsOneWidget);
    expect(find.text(Strings.comingLater), findsOneWidget);
    expect(find.text('Soon'), findsOneWidget);
  });
}
