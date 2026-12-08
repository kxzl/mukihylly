// Turns `static const String name = 'English';` in lib/strings.dart into
// `static String get name => _t('name', 'English');`, so the text can be looked
// up in the current language.
//
//   dart run tools/l10n_strings.dart          rewrite lib/strings.dart
//   dart run tools/l10n_strings.dart --check  list what is left, exit 1 if any
//
// Run it after merging a branch that added `static const` texts. It is safe
// to run twice. Texts that already read `_t(...)` are left alone.
import 'dart:io';

/// A public `static const String` and its adjacent string literals.
final RegExp _constString = RegExp(
  r'''static const String ([a-z]\w*) =\s*((?:(?:r?'(?:[^'\\\n]|\\.)*'|r?"(?:[^"\\\n]|\\.)*")\s*)+);''',
);

/// A public `static const List<String>`, which becomes a plain getter.
final RegExp _constList = RegExp(r'static const List<String> ([a-z]\w*) =');

void main(List<String> args) {
  final file = File('lib/strings.dart');
  final source = file.readAsStringSync();
  if (args.contains('--check')) {
    final left = [
      ..._constString.allMatches(source).map((m) => m[1]),
      ..._constList.allMatches(source).map((m) => m[1]),
    ];
    stdout.writeln(
      left.isEmpty
          ? 'Every public text in lib/strings.dart can be translated.'
          : 'Not translatable yet (run dart run tools/l10n_strings.dart): '
                '${left.join(', ')}',
    );
    exit(left.isEmpty ? 0 : 1);
  }
  final rewritten = source
      .replaceAllMapped(
        _constString,
        (m) =>
            "static String get ${m[1]} => _t('${m[1]}', ${m[2]!.trimRight()});",
      )
      .replaceAllMapped(
        _constList,
        (m) => 'static List<String> get ${m[1]} =>',
      );
  file.writeAsStringSync(rewritten);
  Process.runSync('dart', ['format', file.path]);
  stdout.writeln('Rewrote ${file.path}.');
}
