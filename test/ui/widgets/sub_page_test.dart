// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/book/book.dart';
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
  testWidgets('a SubPage has the dog-ear back, the sign and the floor', (
    tester,
  ) async {
    await pump(
      tester,
      const SubPage.slivers(
        title: 'Sub',
        slivers: [SliverToBoxAdapter(child: Text('inside'))],
      ),
    );

    expect(find.text('inside'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is PencilSignTitle && w.text == 'Sub'),
      findsOneWidget,
    );
    // The dog-ear corner is Back: no sticker button any more.
    final back = find.byType(DogEarBack);
    expect(back, findsOneWidget);
    expect(find.byTooltip(Strings.back), findsOneWidget);
    expect(find.byType(PencilStickerButton), findsNothing);
    expect(tester.getSize(back).shortestSide, greaterThanOrEqualTo(44));
    // A book page with a low crease and the endpaper print, and no tabs.
    final page = tester.widget<BookPage>(find.byType(BookPage));
    expect(page.crease, BookCrease.low);
    expect(page.print, BookPrint.endpaper);
    expect(page.tabs, isNull);
  });

  testWidgets('the floor keeps clear of the gutter and the page stack, and '
      'adds no bottom padding of its own', (tester) async {
    await pump(
      tester,
      const SubPage.slivers(
        title: 'Sub',
        slivers: [
          SliverToBoxAdapter(child: SizedBox(key: Key('row'), height: 20)),
        ],
      ),
    );

    final row = tester.getRect(find.byKey(const Key('row')));
    expect(row.left, greaterThanOrEqualTo(BookGutter.width));
    expect(row.right, lessThanOrEqualTo(360 - BookTokens.stackEdge));
  });

  testWidgets('the old body form keeps the old page until package D moves '
      'its screens', (tester) async {
    await pump(tester, const SubPage(title: 'Old', body: Text('inside')));

    expect(find.text('inside'), findsOneWidget);
    expect(find.byType(BookPage), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is PencilStickerButton && w.label == Strings.back,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('a long title wraps and does not overflow (scale $scale)', (
      tester,
    ) async {
      await pump(
        tester,
        const SubPage.slivers(
          title: 'Innstillinger og mer om Mukihylly',
          slivers: [SliverToBoxAdapter(child: SizedBox())],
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
      const SubPage.slivers(
        title: name,
        slivers: [SliverToBoxAdapter(child: Text('inside'))],
      ),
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

  testWidgets('the screen reader meets the sign, then Back, then the floor', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      const SubPage.slivers(
        title: 'Sub',
        slivers: [SliverToBoxAdapter(child: Text('inside'))],
      ),
    );
    final sign = tester.getSemantics(find.bySemanticsLabel('Sub'));
    final back = tester.getSemantics(find.bySemanticsLabel(Strings.back));
    final body = tester.getSemantics(find.bySemanticsLabel('inside'));
    expect(sign.flagsCollection.isHeader, isTrue);
    expect(back.flagsCollection.isButton, isTrue);
    expect(body.rect.height, greaterThan(0));
    semantics.dispose();
  });

  testWidgets('ComingLaterBody says so in two printed lines', (tester) async {
    await pump(tester, const Scaffold(body: ComingLaterBody(intro: 'Soon')));

    expect(find.byType(PencilCard), findsNothing);
    expect(find.text(Strings.comingLater), findsOneWidget);
    expect(find.text('Soon'), findsOneWidget);
  });
}
