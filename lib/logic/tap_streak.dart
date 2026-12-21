/// Counts taps in a row: the [needed]th tap, each within [window] of the one
/// before, completes the streak. It owns no timer; the caller passes the time,
/// so a test needs no clock. Used by the bird that flies over after five taps.
class TapStreak {
  TapStreak({this.needed = 5, this.window = const Duration(seconds: 2)})
    : assert(needed > 0);

  /// Taps that complete the streak.
  final int needed;

  /// The most time between one tap and the next.
  final Duration window;

  int _count = 0;
  DateTime? _last;

  /// How many taps of the streak so far.
  int get count => _count;

  /// A tap at [now]. True when it is the [needed]th of a streak; the streak
  /// then starts again from zero.
  bool tap(DateTime now) {
    final last = _last;
    if (last == null || now.difference(last) > window) _count = 0;
    _last = now;
    if (++_count >= needed) {
      reset();
      return true;
    }
    return false;
  }

  /// Forgets the taps so far.
  void reset() {
    _count = 0;
    _last = null;
  }
}
