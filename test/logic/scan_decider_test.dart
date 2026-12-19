import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/scan_decider.dart';

/// A frame that counts toward a run (top score over the ask score) but does
/// not pass the strict auto-add rule by itself.
MatchResult sure(String id, [List<String> more = const ['x', 'y']]) =>
    MatchResult(
      top: [
        MatchCandidate(id, 0.97),
        for (final m in more) MatchCandidate(m, 0.5),
      ],
      autoAdd: false,
    );

/// A frame that passes the strict auto-add rule.
MatchResult strict(String id) => MatchResult(
  top: [MatchCandidate(id, 0.97), const MatchCandidate('x', 0.5)],
  autoAdd: true,
);

MatchResult unsure(String id, [List<String> more = const ['b', 'c']]) =>
    MatchResult(
      top: [
        MatchCandidate(id, 0.6),
        for (final m in more) MatchCandidate(m, 0.5),
      ],
      autoAdd: false,
    );

void main() {
  group('a sure mug', () {
    test('needs the same mug on two analysed frames in a row', () {
      final d = ScanDecider();
      expect(d.matched(0, sure('a')).sureId, isNull);
      expect(d.matched(400, sure('a')).sureId, 'a');
    });

    test('the same top mug at or above the ask score counts, rule or not', () {
      MatchResult close(double score) => MatchResult(
        top: [MatchCandidate('a', score), MatchCandidate('b', score - 0.01)],
        autoAdd: false,
      );
      final d = ScanDecider();
      const at = ScanDecider.defaultAskScore;
      expect(d.matched(0, close(at)).sureId, isNull);
      expect(d.matched(400, close(at + 0.05)).sureId, 'a');
      final e = ScanDecider();
      e.matched(0, close(at - 0.01));
      expect(e.matched(400, close(at - 0.01)).sureId, isNull);
    });

    test('mixed frames of the same mug, one by the rule, one by score', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      final close = MatchResult(
        top: const [MatchCandidate('a', 0.8), MatchCandidate('b', 0.79)],
        autoAdd: false,
      );
      expect(d.matched(400, close).sureId, 'a');
    });

    test('one frame that passes the strict rule asks at once', () {
      final d = ScanDecider();
      expect(d.matched(0, strict('a')).sureId, 'a');
      expect(d.blocked, 'a');
    });

    test('is not there after one hit', () {
      final d = ScanDecider();
      expect(d.matched(0, sure('a')).sureId, isNull);
      expect(d.matched(400, unsure('a')).sureId, isNull);
      expect(d.matched(800, sure('a')).sureId, isNull);
    });

    test('a different mug in between starts the run again', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      expect(d.matched(400, sure('b')).sureId, isNull);
      expect(d.matched(800, sure('a')).sureId, isNull);
      expect(d.matched(1200, sure('a')).sureId, 'a');
    });

    test('an empty frame breaks the run, a moving one does not', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      d.unsteady(200);
      expect(d.matched(100, sure('a')).sureId, 'a', reason: 'not stale');
      final e = ScanDecider();
      e.matched(0, sure('a'));
      e.empty(400);
      expect(e.matched(800, sure('a')).sureId, isNull);
    });

    test('says so once, then the mug is in cool-down', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      expect(d.matched(400, sure('a')).sureId, 'a');
      expect(d.blocked, 'a');
      for (var t = 800; t < 6000; t += 400) {
        final r = d.matched(t, sure('a'));
        expect(r.sureId, isNull, reason: 'at $t');
        expect(r.pill, ScanPill.done);
      }
    });
  });

  group('cool-down', () {
    ScanDecider added() {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      d.matched(400, sure('a'));
      return d;
    }

    test('the same mug after an empty outline of 1.5 s is sure again', () {
      final d = added();
      d.empty(1000);
      d.empty(2000);
      d.empty(2600); // 1.6 s away
      d.matched(3000, sure('a'));
      expect(d.matched(3400, sure('a')).sureId, 'a');
    });

    test('coming back before 1.5 s changes nothing', () {
      final d = added();
      d.empty(1000);
      d.empty(2000); // 1.0 s away
      d.matched(2400, sure('a')); // back: blocked, the away time restarts
      d.empty(2800);
      d.matched(3200, sure('a'));
      expect(d.matched(3600, sure('a')).sureId, isNull);
      expect(d.blocked, 'a');
    });

    test('another mug for 1.5 s also frees it', () {
      final d = added();
      d.matched(1000, sure('b'));
      d.matched(1700, unsure('b'));
      d.matched(2600, unsure('b')); // 1.6 s of another mug
      d.matched(3000, sure('a'));
      expect(d.matched(3400, sure('a')).sureId, 'a');
    });

    test('another mug is not held back by it', () {
      final d = added();
      d.matched(1000, sure('b'));
      expect(d.matched(1400, sure('b')).sureId, 'b');
    });

    test('moving frames do not count as away', () {
      final d = added();
      d.unsteady();
      d.matched(5000, sure('a'));
      expect(d.matched(5400, sure('a')).sureId, isNull);
    });

    test('a pause keeps it', () {
      final d = added();
      d.pause();
      expect(d.blocked, 'a');
    });
  });

  group('the unsure strip', () {
    test('shows the top 3 after 2.5 s of steady frames with no sure mug', () {
      final d = ScanDecider();
      ScanDecision last = d.matched(0, unsure('a'));
      expect(last.strip, isEmpty);
      for (var t = 400; t < 2500; t += 400) {
        last = d.matched(t, unsure('a'));
        expect(last.strip, isEmpty, reason: 'at $t');
      }
      last = d.matched(2800, unsure('a', ['b', 'c', 'd']));
      expect(last.strip, ['a', 'b', 'c']);
    });

    test('follows every frame once it shows', () {
      final d = ScanDecider();
      d.matched(0, unsure('a'));
      d.matched(2600, unsure('a'));
      final r = d.matched(3000, unsure('q', ['r', 's', 't']));
      expect(r.strip, ['q', 'r', 's']);
    });

    test('stays through a short empty moment, goes after 1 s of empty', () {
      final d = ScanDecider();
      d.matched(0, unsure('a'));
      d.matched(2600, unsure('a'));
      expect(d.empty(3000).strip, isNotEmpty);
      expect(d.empty(3600).strip, isNotEmpty);
      expect(d.empty(4000).strip, isEmpty);
      expect(d.strip, isEmpty);
      // A new mug starts the 2.5 s clock again, with no old candidates.
      expect(d.matched(4400, unsure('z')).strip, isEmpty);
    });

    test(
      'a mug back before 1 s keeps the strip and the empty clock restarts',
      () {
        final d = ScanDecider();
        d.matched(0, unsure('a'));
        d.matched(2600, unsure('a'));
        d.empty(3000);
        expect(d.matched(3500, unsure('a')).strip, isNotEmpty);
        // The empty time counts from here, not from 3000.
        expect(d.empty(4200).strip, isNotEmpty);
        expect(d.empty(5300).strip, isEmpty);
      },
    );

    test('a moving frame does not restart the clock', () {
      final d = ScanDecider();
      d.matched(0, unsure('a'));
      d.unsteady();
      expect(d.matched(2600, unsure('a')).strip, isNotEmpty);
    });

    test('a mug that is not sure but repeats never becomes sure', () {
      final d = ScanDecider();
      for (var t = 0; t < 4000; t += 400) {
        expect(d.matched(t, unsure('a')).sureId, isNull);
      }
    });
  });

  group('the pill', () {
    test('says fit, hold, looking, done', () {
      final d = ScanDecider();
      expect(d.empty(0).pill, ScanPill.fit);
      expect(d.unsteady().pill, ScanPill.hold);
      expect(d.matched(400, unsure('a')).pill, ScanPill.looking);
      d.matched(800, sure('a'));
      expect(d.matched(1200, sure('a')).pill, ScanPill.done);
    });

    test('an empty result list is an empty outline', () {
      final d = ScanDecider();
      expect(
        d.matched(0, const MatchResult(top: [], autoAdd: false)).pill,
        ScanPill.fit,
      );
    });
  });

  group('a result that is older than the last bad frame', () {
    test('does not advance the run or the cool-down', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      d.empty(500);
      // The look of the frame at 300 ends after the empty frame at 500.
      expect(d.matched(300, sure('a')).sureId, isNull);
      // The run was broken by the empty frame, so two new hits are needed.
      expect(d.matched(900, sure('a')).sureId, isNull);
      expect(d.matched(1300, sure('a')).sureId, 'a');
    });

    test('a stale hit does not reset the away clock of a blocked mug', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      expect(d.matched(400, sure('a')).sureId, 'a');
      d.empty(1000);
      d.empty(2000);
      d.empty(2600);
      // 1.6 s empty: the mug is free. A stale look of frame 900 changes nothing.
      d.matched(900, sure('a'));
      expect(d.blocked, isNull);
    });

    test('an unsteady frame does not make older results stale', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      d.unsteady(600);
      expect(d.matched(400, sure('a')).sureId, 'a');
    });

    test('a moving frame says "Hold still" only instead of "Fit a mug"', () {
      final d = ScanDecider();
      expect(d.unsteady().pill, ScanPill.hold);
      d.matched(0, unsure('a'));
      expect(d.unsteady().pill, ScanPill.looking);
    });

    test('a result for a newer frame still counts', () {
      final d = ScanDecider();
      d.empty(500);
      expect(d.matched(900, sure('a')).pill, ScanPill.looking);
    });
  });

  group('a mug that was turned down', () {
    test('stays blocked but the pill does not say it was dealt with', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      expect(d.matched(400, sure('a')).pill, ScanPill.done);
      d.dismiss();
      final next = d.matched(800, sure('a'));
      expect(next.sureId, isNull);
      expect(next.pill, ScanPill.fit);
      expect(d.blocked, 'a');
    });

    test('a mug that was added says it was dealt with', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      d.matched(400, sure('a'));
      expect(d.matched(800, sure('a')).pill, ScanPill.done);
    });
  });
}
