import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Waits, in real time, until [done] is true. Use it where a test waits for
/// real file I/O (a plain `test`, or inside `tester.runAsync`): it polls, so it
/// returns as soon as the work is done and does not guess how long the work
/// takes on a busy machine. [timeout] only bounds a hang.
Future<void> waitFor(
  bool Function() done, {
  String reason = 'the condition',
  Duration timeout = const Duration(seconds: 20),
}) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > timeout) {
      throw TestFailure('Timed out after $timeout waiting for $reason.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

/// Completes with the next notification of [source]. Call it before the work
/// that notifies, and await the result after.
Future<void> nextNotification(Listenable source) {
  final done = Completer<void>();
  void listener() {
    source.removeListener(listener);
    done.complete();
  }

  source.addListener(listener);
  return done.future;
}

/// Gives work that must NOT happen a moment to wrongly start. A late bug can
/// slip past it on a slow machine (the test then passes), but a slow machine
/// never makes it fail. Pair it with a [waitFor] on what must happen.
Future<void> letItNotHappen() =>
    Future<void>.delayed(const Duration(milliseconds: 30));

/// Like [waitFor], for work that runs in the widget test's fake-async zone but
/// waits on real I/O: it gives real time and pumps, until [done] is true.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  String reason = 'the condition',
  Duration timeout = const Duration(seconds: 20),
}) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed > timeout) {
      throw TestFailure('Timed out after $timeout waiting for $reason.');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump();
  }
}
