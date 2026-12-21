import 'package:flutter/widgets.dart';

import 'strings_fi.dart';
import 'strings_nb.dart';
import 'strings_sv.dart';

/// The language `Strings` reads from, and the translation tables.
///
/// English lives in `lib/strings.dart` next to each key and is the fallback:
/// a table that has no entry for a key (or an empty one) shows the English
/// text. A table is a `Map<String, String>` keyed by the `Strings` getter name.
abstract final class L10n {
  /// The language codes the Language setting offers, English first.
  static const List<String> supported = ['en', 'nb', 'fi', 'sv'];

  /// The translation of each language that has one. English is not here.
  static const Map<String, Map<String, String>> tables = {
    'nb': stringsNb,
    'fi': stringsFi,
    'sv': stringsSv,
  };

  static String _language = 'en';
  static Map<String, String> _table = const {};

  /// The language code in use: one of [supported].
  static String get language => _language;

  /// [language] as a [Locale], for `MaterialApp.locale`.
  static Locale get locale => Locale(_language);

  /// The language to show: [chosen] when it is one the app has, else the
  /// first language of the [phone]'s list that the app has, else English.
  /// Every kind of Norwegian is Norwegian bokmal.
  static String resolve(String chosen, List<Locale> phone) {
    if (supported.contains(chosen)) return chosen;
    for (final locale in phone) {
      final code = switch (locale.languageCode) {
        'no' || 'nn' => 'nb',
        final code => code,
      };
      if (supported.contains(code)) return code;
    }
    return 'en';
  }

  /// Switches the language. An unknown code means English. Cheap: call it
  /// from `build`. It does not rebuild anything by itself: the app shell
  /// rebuilds the tree when the language changes.
  static void setLanguage(String code) {
    _language = supported.contains(code) ? code : 'en';
    _table = tables[_language] ?? const {};
  }

  /// The text for [key] in the current language, or [english].
  static String text(String key, String english) {
    final translated = _table[key];
    return translated == null || translated.isEmpty ? english : translated;
  }
}
