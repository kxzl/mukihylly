// The red rule (owner, 2026-12-23): in a question the red button is the answer
// that loses nothing. Each question is opened in the test of its own page, with
// `expectAnswers`; here is the rule itself and the list of all questions.
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/theme/app_theme.dart';
import 'package:mukihylly/ui/pencil/pencil.dart';

import '../helpers/answers.dart';
import '../helpers/bundled_fonts.dart';

void main() {
  setUpAll(loadBundledFonts);

  /// Every question of the app: the file, then what each one in it loses. A new
  /// question goes here, and gets `expectAnswers` in the test of its page.
  const questions = {
    // A mug you have already: add one more copy.
    'lib/ui/screens/scan_screen.dart': ['loses: false'],
    // Remove a mug that has a note, a photo or more.
    'lib/ui/widgets/toggle_mark.dart': ['loses: true'],
    // Remove your photo.
    'lib/ui/screens/mug_detail_screen.dart': ['loses: true'],
    // Remove the pictures, the scenes or what the camera needs.
    'lib/ui/screens/settings/room.dart': ['loses: true'],
    // A download on a connection that may cost money.
    'lib/ui/widgets/download_block.dart': ['loses: true'],
    // Get the mugs from before; undo a copy brought back; bring a copy back.
    'lib/ui/screens/settings/backup_actions.dart': [
      'loses: BackupScope.of(context).store.value.entries.isNotEmpty',
      'loses: true',
      'loses: !empty',
    ],
    // Delete the mugs from before.
    'lib/ui/screens/settings/delete_kept.dart': ['loses: true'],
    // Leave without the finished photo.
    'lib/ui/screens/my_photo_screen.dart': ['loses: true'],
  };

  /// Notes that ask nothing with a loss: a choice, a form or a card.
  const others = {
    // Choose what to list. One button: Done.
    'lib/ui/screens/missing/missing_chips.dart',
    // Cancel, or Save the day you got the mug (red).
    'lib/ui/screens/owned_since_sheet.dart',
    // The card of a missing mug: "I have it" is red, Close is white.
    'lib/ui/screens/series/missing_mug_card.dart',
    // The camera or the name.
    'lib/ui/widgets/add_mug.dart',
    // Asked once: "Get the pictures" is red, "Not now" is white.
    'lib/ui/widgets/pictures_ask.dart',
    // Feedback by e-mail or on GitHub.
    'lib/ui/widgets/feedback_dialog.dart',
  };

  test('every question says what its yes loses, and is on the list', () {
    final found = <String, List<String>>{};
    final notes = <String>{};
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') ||
          file.path.startsWith('lib/ui/pencil/') ||
          file.path.startsWith('lib/preview/')) {
        continue;
      }
      final text = file.readAsStringSync();
      final loses = [
        for (final m in RegExp(r'loses: [^,]+').allMatches(text)) m[0]!,
      ];
      if (loses.isNotEmpty) found[file.path] = loses;
      if (text.contains('PencilNoteDialog(')) notes.add(file.path);
      expect(
        text,
        isNot(matches(RegExp(r'\b(AlertDialog|SimpleDialog|showDialog)\b'))),
        reason: '${file.path}: a question is a note of the kit',
      );
    }
    expect(found, questions);
    expect(notes.difference(questions.keys.toSet()), others);
  });

  for (final loses in [true, false]) {
    testWidgets('loses $loses: red is on the safe answer; Back and a tap '
        'outside are a no', (tester) async {
      final answers = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => answers.add(
                await showPencilConfirm(
                  context,
                  title: 'Sure?',
                  confirmLabel: 'Yes',
                  cancelLabel: 'No',
                  loses: loses,
                ),
              ),
              child: const Text('Ask'),
            ),
          ),
        ),
      );
      for (final answer in [
        () => tester.tap(find.text('No')),
        () => tester.tapAt(const Offset(2, 2)),
        () => tester.binding.handlePopRoute(),
        () => tester.tap(find.text('Yes')),
      ]) {
        await tester.tap(find.text('Ask'));
        await tester.pumpAndSettle();
        expectAnswers(
          tester,
          red: loses ? 'No' : 'Yes',
          white: loses ? 'Yes' : 'No',
          no: 'No',
        );
        await answer();
        await tester.pumpAndSettle();
        expect(find.text('Sure?'), findsNothing);
      }
      expect(answers, [false, false, false, true]);
    });
  }
}
