import 'package:flutter/widgets.dart';

/// The room at the foot of Home that the nav strip covers. Home puts it
/// above its whole body: a list gives itself this much bottom padding, so its
/// last row can scroll clear of the strip, and a sticky note shown on Home
/// stands this much higher. Zero outside Home.
class HomeNavInset extends InheritedWidget {
  const HomeNavInset({super.key, required this.bottom, required super.child});

  final double bottom;

  /// The inset of the Home above [context], or 0 if there is none.
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeNavInset>()?.bottom ?? 0;

  /// The same, read once without a dependency (outside a build, as a note
  /// shown from a tap does).
  static double read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeNavInset>()?.bottom ?? 0;

  @override
  bool updateShouldNotify(HomeNavInset old) => bottom != old.bottom;
}
