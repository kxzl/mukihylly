import 'package:flutter/widgets.dart';

import '../book/book_tabs.dart';

/// The room at the foot of a page that the index tabs cover, for the
/// Overview body until package D turns it into slivers on a `BookPage`
/// (then this file goes). Everything else reads [BookTabs.insetOf]; this
/// falls back to it when no [HomeNavInset] is above. Zero outside Home.
class HomeNavInset extends InheritedWidget {
  const HomeNavInset({super.key, required this.bottom, required super.child});

  final double bottom;

  /// The inset of the Home above [context], or 0 if there is none.
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeNavInset>()?.bottom ??
      BookTabs.insetOf(context);

  @override
  bool updateShouldNotify(HomeNavInset old) => bottom != old.bottom;
}
