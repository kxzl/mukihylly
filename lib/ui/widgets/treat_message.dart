import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../strings.dart';
import '../collection_scope.dart';
import '../motion/sticky_note_toast.dart';
import '../treat_scope.dart';

/// Sits once in the home screen and shows the "new scene is ready" slip once, as soon
/// as the treat has unlocked. The note says nothing about ratings, and what
/// the user does with it changes nothing else.
class TreatMessageHost extends StatefulWidget {
  const TreatMessageHost({super.key, required this.child});

  final Widget child;

  @override
  State<TreatMessageHost> createState() => _TreatMessageHostState();
}

class _TreatMessageHostState extends State<TreatMessageHost> {
  bool _scheduled = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _show() {
    _scheduled = false;
    if (!mounted) return;
    final treat = TreatScope.of(context);
    if (!treat.messageDue) return;
    // Under another screen or dialog it waits: coming back builds this anew.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (StickyNoteToast.isShowing(context)) {
      _scheduled = true;
      _timer = Timer(const Duration(seconds: 1), _show);
      return;
    }
    // Marked first, so the slip can never come a second time.
    treat.markMessageShown();
    StickyNoteToast.show(
      context,
      message: Strings.treatReady(treat.sceneTitles),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the settings change, which is when the unlock happens.
    CollectionScope.of(context);
    // And when Home comes back on top.
    ModalRoute.of(context);
    if (!_scheduled && TreatScope.of(context).messageDue) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _show());
    }
    return widget.child;
  }
}
