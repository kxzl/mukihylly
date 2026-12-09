import 'package:flutter/widgets.dart';

import '../book/book_tabs.dart';

/// The room at the foot of a page that the index tabs cover, for what has not
/// moved to [BookTabs.insetOf] yet. A book page reports its own tabs through
/// [BookTabs.insetOf]; this reads that when no [HomeNavInset] is above. Home
/// no longer provides one: the Overview floor gives one to its body until
/// package D turns that into slivers, and package E moves the toast to
/// [BookTabs.insetOf]. Zero outside Home.
class HomeNavInset extends InheritedWidget {
  const HomeNavInset({super.key, required this.bottom, required super.child});

  final double bottom;

  /// The inset of the Home above [context], or 0 if there is none.
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeNavInset>()?.bottom ??
      BookTabs.insetOf(context);

  /// The same, read once without a dependency (outside a build, as a note
  /// shown from a tap does).
  static double read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeNavInset>()?.bottom ??
      context.getInheritedWidgetOfExactType<BookTabsInset>()?.notifier?.value ??
      0;

  @override
  bool updateShouldNotify(HomeNavInset old) => bottom != old.bottom;
}
