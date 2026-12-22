import 'package:flutter/foundation.dart';

/// The mugs that have an Undo on offer. While a mug is held, its own photo
/// file must not be deleted, however long that takes (the mug page offers Undo
/// with no clock, and so does a note while a screen reader is on). It tells its
/// listeners when the last hold on a mug ends.
///
/// Held in memory only: if the app is killed, the removal counts.
class UndoHolds extends ChangeNotifier {
  final Map<String, int> _count = {};

  /// True while at least one Undo for [mugId] is on offer.
  bool holds(String mugId) => _count.containsKey(mugId);

  /// Holds [mugId] until the returned function is called. Calling it again
  /// does nothing.
  VoidCallback hold(String mugId) {
    _count.update(mugId, (n) => n + 1, ifAbsent: () => 1);
    var held = true;
    return () {
      if (!held) return;
      held = false;
      final left = _count[mugId]! - 1;
      if (left > 0) {
        _count[mugId] = left;
        return;
      }
      _count.remove(mugId);
      notifyListeners();
    };
  }
}
