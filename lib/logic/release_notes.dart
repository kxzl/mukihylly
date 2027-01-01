/// The notes of each version, as written in `tools/release/notes/<version>.txt`:
/// one `<xx-YY>...</xx-YY>` block per language, one point per line. The same
/// files are sent to Google Play and make `CHANGELOG.md`.
library;

/// The block each app language reads. English is the fallback.
const Map<String, String> _blockOf = {
  'en': 'en-US',
  'nb': 'no-NO',
  'fi': 'fi-FI',
  'sv': 'sv-SE',
};

final RegExp _block = RegExp(r'<([a-z]{2}-[A-Z]{2})>(.*?)</\1>', dotAll: true);
final RegExp _bullet = RegExp('^[\u2022*-]\\s+');
final RegExp _version = RegExp(r'^\d+\.\d+\.\d+$');

/// What is new in one version.
class ReleaseNote {
  const ReleaseNote(this.version, this._points);

  /// Such as "0.2.1".
  final String version;

  /// The points of each block, by its tag. None is empty.
  final Map<String, List<String>> _points;

  /// The points in the app [language], or in English when it has no block.
  List<String> points(String language) =>
      _points[_blockOf[language]] ?? _points[_blockOf['en']]!;
}

/// The note of one file, or null when [version] is no version or [text] has no
/// English block. A block that is not closed or is empty counts as missing.
ReleaseNote? parseReleaseNote(String version, String text) {
  if (!_version.hasMatch(version)) return null;
  final blocks = <String, List<String>>{};
  for (final match in _block.allMatches(text)) {
    final points = [
      for (final line in match[2]!.split('\n'))
        if (line.trim().isNotEmpty) line.trim().replaceFirst(_bullet, ''),
    ];
    if (points.isNotEmpty) blocks[match[1]!] = points;
  }
  return blocks.containsKey(_blockOf['en'])
      ? ReleaseNote(version, blocks)
      : null;
}

/// Compares two "x.y.z" versions number by number: 0.2.10 is after 0.2.9.
int compareVersions(String a, String b) {
  final left = a.split('.').map(int.parse).toList();
  final right = b.split('.').map(int.parse).toList();
  for (var i = 0; i < left.length && i < right.length; i++) {
    if (left[i] != right[i]) return left[i].compareTo(right[i]);
  }
  return left.length.compareTo(right.length);
}

/// The notes of [files] (text by version), newest first. A file that cannot be
/// read as a note is left out.
List<ReleaseNote> releaseNotes(Map<String, String> files) => [
  for (final MapEntry(:key, :value) in files.entries)
    ?parseReleaseNote(key, value),
]..sort((a, b) => compareVersions(b.version, a.version));
