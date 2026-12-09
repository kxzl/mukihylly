import 'package:flutter/rendering.dart';

import '../../theme/app_theme.dart';
import '../pencil/pencil_print.dart';

/// The print on a page's paper (style guide section 1): [floor] sparse dots
/// and sprigs on the floor sheet, [endpaper] sprigs and berries on Settings
/// and sub-pages, [plain] none. Prints stay under 10 % ink.
///
/// The tiles are drawn in code by `PencilPrint` (one small image per kind and
/// theme, made on first use or by `PencilPrint.warm`) and painted with a
/// plain image shader: one rectangle per frame, nothing offscreen.
enum BookPrint { floor, endpaper, plain }

/// Paints [print] over the paper of a box; [BookPrint.plain] paints nothing.
class BookPrintPainter extends CustomPainter {
  const BookPrintPainter(this.print, {required this.dark});

  final BookPrint print;
  final bool dark;

  /// The kit print of [print], or null for plain paper.
  static PencilPrintKind? kindOf(BookPrint print) => switch (print) {
    BookPrint.floor => PencilPrintKind.floor,
    BookPrint.endpaper => PencilPrintKind.endpaper,
    BookPrint.plain => null,
  };

  @override
  void paint(Canvas canvas, Size size) {
    final kind = kindOf(print);
    if (kind == null || size.isEmpty) return;
    // The snapped palette of the theme, as every kit piece uses.
    PencilPrint.paint(
      canvas,
      Offset.zero & size,
      kind,
      dark ? PencilStyle.dark : PencilStyle.light,
    );
  }

  @override
  bool shouldRepaint(BookPrintPainter old) =>
      old.print != print || old.dark != dark;
}
