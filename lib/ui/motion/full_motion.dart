import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Motion "Full" for the framework's own clocks. With Remove animations on,
/// every `AnimationController` runs at 5 percent of its length, whatever
/// `MediaQuery` says; [force] turns that off.
mixin FullMotion on SemanticsBinding {
  /// True while the Motion setting is Full.
  static bool force = false;

  @override
  bool get disableAnimations => !force && super.disableAnimations;
}

/// The app's binding. Call it in place of
/// `WidgetsFlutterBinding.ensureInitialized`, once.
class AppBinding extends WidgetsFlutterBinding with FullMotion {}
