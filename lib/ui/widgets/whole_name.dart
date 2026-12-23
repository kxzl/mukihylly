import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../logic/word_breaks.dart';

/// A mug name, or a sentence that holds one, in a narrow place: a word that is
/// wider than a line breaks between two syllables, with a hyphen
/// ([breakLongWords]), and never for a worse cut under [maxLines]
/// ([wholeText]). A screen reader gets the text as it is written.
class WholeName extends StatelessWidget {
  const WholeName(
    this.name, {
    super.key,
    required this.style,
    this.align,
    this.joints = const [],
    this.maxLines,
  });

  final String name;

  /// The good breaks of long words, from the catalog (`Mug.nameJoints`).
  final List<String> joints;
  final TextStyle? style;
  final TextAlign? align;

  /// The most lines, with an ellipsis after; null for as many as it takes.
  final int? maxLines;

  /// Measured once per name and width: a shelf scrolls without measuring again.
  static final Map<
    (String, List<String>, String, TextStyle, TextScaler, double, int?),
    String
  >
  _known = {};

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    var whole = DefaultTextStyle.of(context).style.merge(style);
    // [Text] draws bold with the phone's "bold text" on: measure what it draws.
    if (MediaQuery.boldTextOf(context)) {
      whole = whole.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final language = L10n.language;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (_known.length >= 1024) _known.clear();
        final text =
            _known[(
              name,
              joints,
              language,
              whole,
              scaler,
              width,
              maxLines,
            )] ??= wholeText(
              name,
              style: whole,
              scaler: scaler,
              width: width,
              joints: joints,
              finnish: language == 'fi',
              maxLines: maxLines,
            );
        return Text(
          text,
          semanticsLabel: name,
          textAlign: align,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }
}

/// [text] as [WholeName] prints it in [width]: hyphens where a word would
/// break without one. With [maxLines], a text that the hyphens would push over
/// them takes the latest single hyphen that holds it; with none it stays as
/// written, unless it was cut anyway and as written shows a word broken with no
/// hyphen.
String wholeText(
  String text, {
  required TextStyle style,
  required TextScaler scaler,
  required double width,
  List<String> joints = const [],
  bool finnish = false,
  int? maxLines,
}) {
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  );
  void lay(String part, [double most = double.infinity]) => painter
    ..text = TextSpan(text: part, style: style)
    ..layout(maxWidth: most);
  final room = math.max<double>(0, width);
  bool fits(String part) {
    lay(part);
    return painter.width <= room;
  }

  var broken = breakLongWords(
    text,
    finnish: finnish,
    joints: joints,
    fits: fits,
  );
  if (maxLines != null && broken != text) {
    bool over(String s) {
      painter.maxLines = maxLines;
      lay(s, room);
      return painter.didExceedMaxLines;
    }

    if (over(broken)) {
      // One hyphen further on, after the words before it, may hold it all.
      final one = _oneBreak(text, finnish: finnish, fits: fits).where((s) {
        return !over(s) && !_cutsAWord(painter, s, maxLines);
      }).firstOrNull;
      if (one != null) {
        broken = one;
      } else if (!over(text) || !_cutsAWord(painter, text, maxLines)) {
        broken = text;
      }
    }
  }
  painter.dispose();
  return broken;
}

/// [text] with one hyphen and line break in a word that is wider than a line,
/// for each place where it may go, the latest first. Two letters may follow the
/// hyphen here.
Iterable<String> _oneBreak(
  String text, {
  required bool finnish,
  required bool Function(String part) fits,
}) sync* {
  for (final word in RegExp(r'[^\s-]+-?').allMatches(text).toList()) {
    if (fits(word[0]!)) continue;
    final breaks = wordBreaks(word[0]!, finnish: finnish, tail: 2);
    for (final b in breaks.reversed) {
      final at = word.start + b;
      yield '${text.substring(0, at)}-\n${text.substring(at)}';
    }
  }
}

/// Whether one of the first [lines] lines of [text] ends inside a word.
bool _cutsAWord(TextPainter painter, String text, int lines) {
  final letters = RegExp(r'\p{L}{2}', unicode: true);
  var at = 0;
  for (var line = 1; line < lines; line++) {
    final end = painter.getLineBoundary(TextPosition(offset: at)).end;
    if (end <= at || end >= text.length) return false;
    if (letters.hasMatch(text.substring(end - 1, end + 1))) return true;
    at = end;
    while (at < text.length && text[at].trim().isEmpty) {
      at++;
    }
  }
  return false;
}
