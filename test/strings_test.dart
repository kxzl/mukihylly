import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';

const String stringsFile = 'lib/strings.dart';

/// The start of a `Text(`, `Text.rich(` or `SelectableText(` call.
final RegExp textCall = RegExp(r'\b(?:Selectable)?Text(?:\.rich)?\(');

/// A comment, a quote, a bracket or a comma.
final RegExp token = RegExp(r'''//[^\n]*|/\*[\s\S]*?\*/|['"()\[\]{},]''');

/// True if the first argument of the call that opens just before [start] holds
/// a string literal, also inside `??`, `?:` or a nested call.
bool hasLiteral(String source, int start) {
  var depth = 0;
  for (final match in token.allMatches(source, start)) {
    switch (match[0]) {
      case "'" || '"':
        return true;
      case '(' || '[' || '{':
        depth++;
      case ')' || ']' || '}':
        if (depth-- == 0) return false;
      case ',':
        if (depth == 0) return false;
    }
  }
  return false;
}

/// A named argument that a user sees or hears, given a string literal.
final RegExp literalArgument = RegExp(
  r'''\b(?:semanticsLabel|semanticLabel|tooltip|hintText|labelText):\s*r?['"]''',
);

/// The number of `Text` calls and user-facing arguments in [source] that are
/// given a string literal.
int literalTexts(String source) =>
    textCall
        .allMatches(source)
        .where((call) => hasLiteral(source, call.end))
        .length +
    literalArgument.allMatches(source).length;

void main() {
  test('no string literal is passed to Text in lib/', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && f.path != stringsFile)
        .toList();

    expect(files.map((f) => f.path), contains('lib/app.dart'));
    expect([
      for (final file in files)
        if (literalTexts(file.readAsStringSync()) > 0) file.path,
    ], isEmpty);
  });

  test('the scan finds a literal passed to Text', () {
    const samples = [
      "Text('a')",
      'const Text("a")',
      "Text(r'a')",
      "Text('''a''')",
      "Text(\n  'a',\n)",
      "Text( // note\n  'a')",
      r"Text('$count mugs')",
      "Text(name ?? 'a')",
      "Text(done ? Strings.appName : 'a')",
      "Text(format(1, 'a'))",
      "Text.rich(TextSpan(text: 'a'))",
      "SelectableText('a')",
      "Text(Strings.appName, semanticsLabel: 'a')",
      "IconButton(tooltip: 'a')",
      "InputDecoration(hintText: 'a')",
    ];

    for (final sample in samples) {
      expect(literalTexts(sample), 1, reason: sample);
    }
  });

  test('the scan accepts text that is not a literal', () {
    const samples = [
      'Text(Strings.appName)',
      "Text(Strings.appName, key: Key('title'))",
      "Text(mug.name, semanticsLabel: label)",
      "Text(/* the mug's name */ mug.name)",
      "TextButton(onPressed: save, child: icon('a'))",
    ];

    for (final sample in samples) {
      expect(literalTexts(sample), 0, reason: sample);
    }
  });

  test('has the app name placeholder, as a constant', () {
    const name = Strings.appName;

    expect(name, 'Mukihylly');
  });
}
