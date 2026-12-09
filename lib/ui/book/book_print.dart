import 'package:flutter/rendering.dart';

/// The print on a page's paper (style guide section 1): [floor] sparse dots
/// and sprigs on the floor sheet, [endpaper] sprigs and berries on Settings
/// and sub-pages, [plain] none. Prints stay under 10 % ink.
///
/// The tiles are made in an isolate after start, like `PencilGrain`, and
/// drawn with an image shader; until they are ready the page is plain paper.
/// Package B2 owns this file from A1 on and draws the tiles.
enum BookPrint { floor, endpaper, plain }

/// Paints [print] over the paper of a box. A1 draws nothing (plain paper);
/// B2 fills it in.
class BookPrintPainter extends CustomPainter {
  const BookPrintPainter(this.print, {required this.dark});

  final BookPrint print;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(BookPrintPainter old) =>
      old.print != print || old.dark != dark;
}
