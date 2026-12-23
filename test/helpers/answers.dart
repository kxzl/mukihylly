import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

/// The open question has two answers: [red], which loses nothing, and [white].
/// The one that changes nothing ([no]) stands first.
void expectAnswers(
  WidgetTester tester, {
  required String red,
  required String white,
  required String no,
}) {
  final answers = tester
      .widgetList<PencilButton>(
        find.descendant(
          of: find.byType(PencilNoteDialog),
          matching: find.byType(PencilButton),
        ),
      )
      .toList();
  expect([for (final b in answers) b.label], unorderedEquals([red, white]));
  expect(answers.first.label, no, reason: 'the order of the answers');
  for (final b in answers) {
    expect(b.primary, b.label == red, reason: 'red is on "$red"');
    expect(b.onPressed, isNotNull, reason: b.label);
  }
}
