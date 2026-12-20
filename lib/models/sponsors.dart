import 'dart:convert';

/// The names on the "Thank you, sponsors" page: `sponsors.json`, which the
/// maintainer publishes next to the manifest (`tools/sponsors`). Plain text
/// only: there are no pictures and no links in it.
class Sponsors {
  const Sponsors({this.names = const [], this.updated});

  /// Nobody yet. The page then shows its friendly empty state.
  static const Sponsors none = Sponsors();

  /// The most names one list may hold, and the longest name kept. A bad or
  /// huge file cannot make the page slow.
  static const int maxNames = 2000;
  static const int maxNameLength = 60;

  /// Reads the bytes of a `sponsors.json`. Throws a [FormatException] for
  /// anything but schema 1 with a `sponsors` list. A sponsor without a usable
  /// name is skipped; unknown fields are ignored.
  factory Sponsors.parse(List<int> bytes) {
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map<String, dynamic> ||
        json['schema'] != 1 ||
        json['sponsors'] is! List) {
      throw const FormatException('Not a sponsors list of schema 1');
    }
    final names = <String>[];
    final seen = <String>{};
    for (final item in json['sponsors'] as List) {
      if (item is! Map<String, dynamic>) continue;
      final name = _clean(item['name']);
      if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
      names.add(name);
      if (names.length >= maxNames) break;
    }
    final updated = json['updated'];
    return Sponsors(
      names: List.unmodifiable(names),
      updated: updated is String ? updated : null,
    );
  }

  static final RegExp _controls = RegExp(
    r'[\u0000-\u001f\u007f\u200b-\u200f\u202a-\u202e\u2066-\u2069]',
  );

  static String _clean(Object? raw) {
    if (raw is! String) return '';
    final text = raw
        .replaceAll(_controls, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.runes.length <= maxNameLength
        ? text
        : String.fromCharCodes(text.runes.take(maxNameLength)).trimRight();
  }

  /// The public sponsors, in the order of the file.
  final List<String> names;

  /// The date the list last changed, as text, or null.
  final String? updated;

  bool get isEmpty => names.isEmpty;
}
