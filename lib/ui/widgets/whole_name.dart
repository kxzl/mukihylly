import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../logic/word_breaks.dart';

/// A mug name in a narrow place, all of it: as many lines as it takes, and a
/// word that is wider than a line breaks between two syllables, with a hyphen
/// ([breakLongWords]). A screen reader gets the name as it is written.
class WholeName extends StatelessWidget {
  const WholeName(
    this.name, {
    super.key,
    required this.style,
    this.align,
    this.joints = const [],
  });

  final String name;

  /// The good breaks of long words, from the catalog (`Mug.nameJoints`).
  final List<String> joints;
  final TextStyle style;
  final TextAlign? align;

  static final Map<
    (String, String, String, TextStyle, TextScaler, double),
    String
  >
  _known = {};

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final whole = DefaultTextStyle.of(context).style.merge(style);
    final language = L10n.language;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (_known.length >= 512) _known.clear();
        final text =
            _known[(name, joints.join(' '), language, whole, scaler, width)] ??=
                _broken(whole, scaler, width, finnish: language == 'fi');
        return Text(text, semanticsLabel: name, textAlign: align, style: style);
      },
    );
  }

  String _broken(
    TextStyle style,
    TextScaler scaler,
    double width, {
    required bool finnish,
  }) {
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    final text = breakLongWords(
      name,
      finnish: finnish,
      joints: joints,
      fits: (part) {
        painter
          ..text = TextSpan(text: part, style: style)
          ..layout();
        return painter.width <= math.max(0, width);
      },
    );
    painter.dispose();
    return text;
  }
}
