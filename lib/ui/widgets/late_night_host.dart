import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../book/book_gag.dart';
import '../motion/sticky_note_toast.dart';
import '../ui_scale.dart';

/// Sits once in Home and, the first time the app is opened between 01:00
/// and 04:59 by the phone's clock, shows one slip: "It is late. The mugs will
/// keep." (The sleeping cat is also on the shelf then: [BookGag.lateNight].)
/// Once per app run. It waits [delay], stays quiet under a dialog, another
/// page or another slip and on a roomy page ([UiScale.isRoomy]), never touches
/// data and says nothing about sleep.
class LateNightHost extends StatefulWidget {
  const LateNightHost({super.key, required this.child});

  final Widget child;

  /// How long after the page appears the slip comes: after the "On this day"
  /// slip, which wins when both are due.
  static const Duration delay = Duration(milliseconds: 1800);

  /// Off in widget tests, on in the app, like the critters. A test sets it.
  static bool? enabled;

  static bool get _on =>
      enabled ?? WidgetsBinding.instance is WidgetsFlutterBinding;

  static bool _shown = false;

  /// Forgets that the slip was shown. For tests.
  static void reset() => _shown = false;

  @override
  State<LateNightHost> createState() => _LateNightHostState();
}

class _LateNightHostState extends State<LateNightHost> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (LateNightHost._on) _timer = Timer(LateNightHost.delay, _show);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _show() {
    if (!mounted || LateNightHost._shown || !BookGag.lateNight) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (StickyNoteToast.isShowing(context)) return;
    // With large text the slip would lie over the first mug: the cat is left.
    if (UiScale.isRoomy(context)) return;
    LateNightHost._shown = true;
    StickyNoteToast.show(
      context,
      message: Strings.lateNight,
      tint: StickyTint.lavender,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
