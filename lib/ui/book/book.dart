/// The pop-up book kit (plan of 2026-12-09, owner decisions D1 to D8): every
/// screen is the right-hand page of an open book. A [BookPage] holds the page
/// sheet, the back wall with the scene, the floor sheet with the page's
/// slivers, the front strip and the book chrome; pieces that stand up wrap
/// themselves in a [StandUp]; Home switches pages with a [BookTurnSwitcher],
/// pushed pages turn in with a `BookTurnRoute` (`motion/page_turn.dart`).
///
/// The one rule every screen follows: text is printed flat on the page and
/// never stands up (only the title sign and a dialog flap, from a snapshot).
library;

export 'book_chrome.dart';
export 'book_gag.dart';
export 'book_page.dart';
export 'book_preview.dart';
export 'book_print.dart';
export 'book_tabs.dart';
export 'bookplate.dart';
export 'book_turn_switcher.dart';
export 'die_cut.dart';
export 'paper_lift.dart';
export 'paper_shadow.dart';
export 'sky_sparkle.dart';
export 'stand_up.dart';
export 'swing_sign.dart';
export 'tab_strip_painters.dart';
