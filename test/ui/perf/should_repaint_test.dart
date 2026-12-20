import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/ui/book/book_chrome.dart';
import 'package:mukihylly/ui/motion/sticky_note_toast.dart';
import 'package:mukihylly/ui/screens/missing/dotted_rule.dart';
import 'package:mukihylly/ui/screens/scenery/tipped_print.dart';
import 'package:mukihylly/ui/screens/settings/printed_panel.dart';

const a = Color(0xFF112233);
const b = Color(0xFF445566);

/// A painter must not repaint when a parent rebuilds with the same colours
/// (every mark rebuilds the pages), and must repaint when a colour changes
/// (the night theme).
void main() {
  void check<T extends CustomPainter>(String name, T Function(Color) make) {
    test('$name: same input does not repaint, a new colour does', () {
      expect(make(a).shouldRepaint(make(a)), isFalse);
      expect(make(a).shouldRepaint(make(b)), isTrue);
    });
  }

  check('SlipPainter', (c) => SlipPainter(fill: c, line: a));
  check('PrintedPanelPainter', (c) => PrintedPanelPainter(fill: c, line: a));
  check('TippedCornersPainter', (c) => TippedCornersPainter(paper: c, line: a));
  check('DottedRulePainter', DottedRulePainter.new);
  check('RibbonPainter', (c) => RibbonPainter(fill: c, line: a));
  check('GutterPainter', GutterPainter.new);
  check('DogEarPainter', (c) => DogEarPainter(fold: c, under: a, line: a));
  check(
    'PageStackPainter',
    (c) => PageStackPainter(line: c, paper: a, bottom: true),
  );
}
