import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/strings.dart';

void main() {
  test('the lines that send the user to Find speak of it, not of a list', () {
    addTearDown(() => L10n.setLanguage('en'));
    for (final (code, list) in const [
      ('en', 'list'),
      ('nb', 'listen'),
      ('fi', 'luettelo'),
      ('sv', 'listan'),
    ]) {
      L10n.setLanguage(code);
      expect(Strings.scanLiveBroken, isNot(contains(list)), reason: code);
      expect(
        Strings.scanLiveBroken,
        contains(Strings.addListTitle),
        reason: code,
      );
      expect(Strings.addListLine, isNot('Find it, then tap it.'), reason: code);
    }
    L10n.setLanguage('en');
    expect(
      Strings.scanLiveBroken,
      startsWith('The camera cannot recognise mugs right now.'),
    );
    expect(Strings.addListLine, contains('name'));
  });
}
