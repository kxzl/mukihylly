import 'package:flutter/foundation.dart';

/// Whether the camera diagnostics readout is on. It is on in a debug build,
/// and in a release or profile build made for a phone test with
/// `--dart-define=MUKI_DIAGNOSTICS=true`. A normal release build has none.
const bool kCaptureDiagnostics =
    kDebugMode || bool.fromEnvironment('MUKI_DIAGNOSTICS');

/// What happened in the camera and cutout flow, as a short list of
/// `name: value` lines the owner can screenshot, and the same lines in the log
/// (`adb logcat -s flutter`). Developer text, English only, never user
/// facing: a normal build creates none of this (see [kCaptureDiagnostics]).
/// DEBUG ONLY: the lines are English on purpose and stay out of
/// `lib/strings.dart`.
class CaptureDiagnostics extends ChangeNotifier {
  /// [now] is a seam for tests.
  CaptureDiagnostics({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Map<String, String> _values = {};
  final List<String> _events = [];

  /// How many events are kept; older ones drop off.
  static const int maxEvents = 6;

  /// The latest value of each name, in the order the names first appeared.
  Map<String, String> get values => Map.unmodifiable(_values);

  /// The latest events, oldest first, each with its time.
  List<String> get events => List.unmodifiable(_events);

  /// Sets [name] to [value] (replaces the old value).
  void set(String name, String value) {
    _values[name] = value;
    debugPrint('[muki-diag] $name: $value');
    notifyListeners();
  }

  /// Adds a line to the event list: lifecycle changes, a retake, a failure.
  void event(String text) {
    final t = _now();
    String two(int n) => n.toString().padLeft(2, '0');
    _events.add('${two(t.hour)}:${two(t.minute)}:${two(t.second)} $text');
    if (_events.length > maxEvents) _events.removeAt(0);
    debugPrint('[muki-diag] event: $text');
    notifyListeners();
  }

  /// Runs [action], stores how long it took in milliseconds under [name], and
  /// returns its result. The time is stored when it throws, too.
  Future<T> time<T>(String name, Future<T> Function() action) async {
    final watch = Stopwatch()..start();
    try {
      return await action();
    } finally {
      set(name, '${watch.elapsedMilliseconds} ms');
    }
  }
}
