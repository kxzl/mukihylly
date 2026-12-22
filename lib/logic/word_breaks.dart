/// Breaks for the long words of mug names. Flutter breaks a word that is wider
/// than its line anywhere, with no hyphen; these put the break between two
/// syllables, with one.
library;

const String _vowels = 'aeiouyåäöæøéü';

/// Consonants that stay together at the start of a syllable. Not in Finnish,
/// where a syllable starts with one consonant at most.
const Set<String> _onsets = {
  'bl', 'br', 'dr', 'fl', 'fr', 'gl', 'gr', 'kj', 'kl', 'kn', 'kr', 'kv', //
  'pl', 'pr', 'sj', 'sk', 'skj', 'skr', 'sp', 'spr', 'st', 'str', 'sv', 'tr',
};

/// The fewest letters on either side of a break.
const int _least = 3;

/// Where [word] may break: the start of each later syllable, that is before
/// the last consonant (or the last [_onsets] cluster) in front of a vowel.
List<int> wordBreaks(String word, {bool finnish = false}) {
  final w = word.toLowerCase();
  // A lower case letter can be longer than its capital in some alphabets.
  if (w.length != word.length) return const [];
  bool vowel(int i) => _vowels.contains(w[i]);
  final letter = RegExp(r'\p{L}', unicode: true);
  bool consonant(int i) => !vowel(i) && letter.hasMatch(w[i]);
  final breaks = <int>[];
  for (var i = _least; i < w.length; i++) {
    if (!vowel(i) || !consonant(i - 1)) continue;
    var start = i - 1;
    if (!finnish) {
      for (var from = i - 3; from < i - 1; from++) {
        if (from >= 0 && _onsets.contains(w.substring(from, i))) {
          start = from;
          break;
        }
      }
    }
    if (start >= _least && w.length - start >= _least) breaks.add(start);
  }
  return breaks;
}

/// [text] with a hyphen and a line break inside each word that does not fit a
/// line, as [fits] says; every other word is left alone. The break is the one
/// nearest the middle of the word whose first part fits, the earlier one on
/// a tie: long words are mostly two words joined, and that joint is mostly there.
/// A rest that still does not fit is broken the same way. A word that has no
/// place to break stays whole.
String breakLongWords(
  String text, {
  required bool Function(String part) fits,
  bool finnish = false,
}) => text.replaceAllMapped(RegExp(r'[^\s-]+-?'), (match) {
  var rest = match[0]!;
  final out = StringBuffer();
  while (!fits(rest)) {
    var at = 0;
    for (final b in wordBreaks(rest, finnish: finnish)) {
      // Twice the distance to the middle.
      if ((at == 0 ||
              (2 * b - rest.length).abs() < (2 * at - rest.length).abs()) &&
          fits('${rest.substring(0, b)}-')) {
        at = b;
      }
    }
    if (at == 0) break;
    out.write('${rest.substring(0, at)}-\n');
    rest = rest.substring(at);
  }
  return '$out$rest';
});
