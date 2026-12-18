import 'dart:typed_data';

import '../logic/mug_matcher.dart';

/// A matcher with no model, for development and tests: it picks plausible
/// mugs from the catalog by a hash of the picture, and is sure (auto-add) on
/// two scans out of three, so both result screens can be seen. Turn it on in a
/// debug build with `--dart-define=MATCHER=fake`. Never part of a release.
class FakeMugMatcher implements MugMatcher {
  FakeMugMatcher(this.mugIds);

  /// The catalog's mug ids, read at every scan (the catalog may load late).
  final List<String> Function() mugIds;

  int _scans = 0;

  @override
  Future<MatchResult> match(Uint8List cutout) async {
    final ids = mugIds();
    final scan = _scans++;
    if (ids.isEmpty) {
      return const MatchResult(top: [], autoAdd: false, why: 'empty catalog');
    }
    var hash = 2166136261;
    for (var i = 0; i < cutout.length; i += 97) {
      hash = ((hash ^ cutout[i]) * 16777619) & 0xFFFFFFFF;
    }
    final sure = scan % 3 != 2;
    final count = ids.length < 5 ? ids.length : 5;
    final top = [
      for (var k = 0; k < count; k++)
        MatchCandidate(
          ids[(hash + k) % ids.length],
          sure ? 0.95 - k * 0.2 : 0.6 - k * 0.08,
        ),
    ];
    return MatchResult(top: top, autoAdd: sure, why: 'fake matcher');
  }

  @override
  Future<void> dispose() async {}
}
