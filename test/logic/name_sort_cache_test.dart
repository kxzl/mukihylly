import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/l10n/l10n.dart';
import 'package:mukihylly/logic/series.dart';
import 'package:mukihylly/models/mug.dart';

/// The sort key of a name is kept: it must follow the language, and a sort
/// must stay cheap (it runs on every letter typed in a search).
void main() {
  tearDown(() => L10n.setLanguage('en'));

  List<String> sorted(List<String> names) =>
      ([for (final n in names) Mug(id: n, name: n)]..sort(compareShownNames))
          .map((m) => m.name)
          .toList();

  test('the kept keys follow the language in use', () {
    const names = ['Åre', 'Zulu', 'Alpha', 'Ärm'];
    L10n.setLanguage('en');
    expect(sorted(names), ['Alpha', 'Åre', 'Ärm', 'Zulu']);
    L10n.setLanguage('nb');
    expect(sorted(names), ['Alpha', 'Zulu', 'Ärm', 'Åre']);
    L10n.setLanguage('sv');
    expect(sorted(names), ['Alpha', 'Zulu', 'Åre', 'Ärm']);
    L10n.setLanguage('en');
    expect(sorted(names), ['Alpha', 'Åre', 'Ärm', 'Zulu']);
  });

  test('sorting again costs little more than a plain compare', () {
    final mugs = [
      for (var i = 0; i < 300; i++)
        Mug(id: 'm$i', name: 'Ålpha summer meadow ${i * 7919 % 300} 0.4 L'),
    ];
    int time(int Function(Mug, Mug) compare) {
      final watch = Stopwatch()..start();
      for (var i = 0; i < 20; i++) {
        [...mugs].sort(compare);
      }
      return watch.elapsedMicroseconds;
    }

    int plain(Mug a, Mug b) =>
        a.localName.toLowerCase().compareTo(b.localName.toLowerCase());

    time(compareShownNames);
    time(plain);
    // Without the kept keys this was about 100 times; the margin is for a
    // loaded machine.
    expect(time(compareShownNames), lessThan(25 * time(plain)));
  });
}
