import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/release_notes.dart';

const _file = '''
<en-US>
• One.
• Two.
</en-US>
<no-NO>
Bare ett.
</no-NO>
''';

void main() {
  test('each language reads its block, one point per line', () {
    final note = parseReleaseNote('0.2.1', _file)!;
    expect(note.points('en'), ['One.', 'Two.']);
    expect(note.points('nb'), ['Bare ett.']);
  });

  test('a language with no block gets English', () {
    final note = parseReleaseNote('0.2.1', _file)!;
    expect(note.points('fi'), ['One.', 'Two.']);
    expect(note.points('sv'), ['One.', 'Two.']);
  });

  test('a broken or empty block counts as missing', () {
    final note = parseReleaseNote(
      '1.0.0',
      '<en-US>\nOne.\n</en-US>\n<no-NO>\nEn.\n<fi-FI>\n\n</fi-FI>',
    )!;
    expect(note.points('nb'), ['One.']);
    expect(note.points('fi'), ['One.']);
  });

  test('a file without English, or not named by a version, is left out', () {
    final notes = releaseNotes({
      '0.2.0': _file,
      '0.2.1': '<no-NO>\nBare norsk.\n</no-NO>',
      '0.2.2': '<en-US>\nNever closed.',
      '0.2.3': '',
      'draft': _file,
    });
    expect(notes.map((n) => n.version), ['0.2.0']);
  });

  test('newest first, by number: 0.2.10 is newer than 0.2.9', () {
    final notes = releaseNotes({
      for (final version in ['0.2.9', '0.2.10', '1.0.0', '0.3.0'])
        version: _file,
    });
    expect(notes.map((n) => n.version), ['1.0.0', '0.3.0', '0.2.10', '0.2.9']);
  });
}
