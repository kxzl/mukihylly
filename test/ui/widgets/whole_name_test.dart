// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';
import 'package:mukihylly/ui/screens/shelf/shelf_mug.dart';
import 'package:mukihylly/ui/widgets/whole_name.dart';

void main() {
  testWidgets('breaks at the joint it is given, and speaks the whole name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Widget at(List<String> joints) => Directionality(
      textDirection: TextDirection.ltr,
      // The test font is as wide as it is tall: ten letters fit.
      child: Center(
        child: SizedBox(
          width: 100,
          child: WholeName(
            'Satamakalatori',
            joints: joints,
            style: const TextStyle(fontSize: 10),
          ),
        ),
      ),
    );

    await tester.pumpWidget(at(const ['Satama|kalatori']));
    expect(find.text('Satama-\nkalatori'), findsOneWidget);
    expect(find.bySemanticsLabel('Satamakalatori'), findsOneWidget);

    // New joints for the same name are not answered from before.
    await tester.pumpWidget(at(const ['Satamaka|latori']));
    expect(find.text('Satamaka-\nlatori'), findsOneWidget);
    handle.dispose();
  });

  group('under a line limit', () {
    // The test font is as wide as it is tall: ten letters fit.
    String at(String text, {int lines = 2}) => wholeText(
      text,
      style: const TextStyle(fontSize: 10),
      scaler: TextScaler.noScaling,
      width: 100,
      joints: const ['Satama|kalatori'],
      maxLines: lines,
    );

    test('the good break when it fits the lines', () {
      expect(at('Satamakalatori'), 'Satama-\nkalatori');
    });

    test('a later break when the good one needs a line more', () {
      expect(at('Satamakalatori ja'), 'Satamaka-\nlatori ja');
    });

    test('the hyphen may follow the words before it on their line', () {
      expect(at('Iso satamakalatori'), 'Iso sata-\nmakalatori');
    });

    test('as written when a hyphen would cut it', () {
      expect(at('Satamakalatori abcde'), 'Satamakalatori abcde');
    });

    test('cut anyway: hyphens where a word would show broken', () {
      expect(
        at('Satamakalatori abcdefgh abcdefgh'),
        'Satama-\nkalatori abcdefgh abcdefgh',
      );
    });

    test('cut anyway: as written when no broken word shows', () {
      expect(
        at('abcdefgh Satamakalatori abcdefgh'),
        'abcdefgh Satamakalatori abcdefgh',
      );
    });
  });

  testWidgets('keeps the line limit and the ellipsis', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 100,
            child: WholeName(
              'Satamakalatori abcdefgh abcdefgh',
              maxLines: 2,
              style: TextStyle(fontSize: 10),
            ),
          ),
        ),
      ),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, startsWith('Satama'));
    expect(text.data, contains('-\n'));
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('a title of several words hyphenates a word wider than the '
      'smallest sign', (tester) async {
    final handle = tester.ensureSemantics();
    const title = 'Iso Satamakalatorikalatorikalatori';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Center(
          child: SizedBox(width: 220, child: PencilSignTitle(title)),
        ),
      ),
    );
    expect(find.textContaining('-\n'), findsOneWidget);
    expect(find.bySemanticsLabel(title), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the name under a shelf step breaks with a hyphen', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Center(
          child: SizedBox(
            width: 150,
            child: ShelfName(
              mug: Mug(
                id: 'a',
                name: 'Satamakalatori',
                nameJoints: ['Satama|kalatori'],
              ),
            ),
          ),
        ),
      ),
    );
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, contains('-\n'));
    expect(text.semanticsLabel, 'Satamakalatori');
    expect(text.maxLines, 2);
  });

  testWidgets('a note about a mug breaks its long word at the joint', (
    tester,
  ) async {
    const message = 'Satamakalatorikalatori is on the shelf';
    late BuildContext context;
    tester.view
      ..physicalSize = const Size(280, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    StickyNoteToast.show(
      context,
      message: message,
      joints: const ['Satama|kalatori|kalatori'],
    );
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.textContaining('Satama'));
    expect(text.data, startsWith('Satama-\n'));
    expect(text.semanticsLabel, message);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
  });
}
