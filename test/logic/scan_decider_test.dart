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
        top: const [MatchCandidate('a', 0.9), MatchCandidate('b', 0.89)],
        autoAdd: false,
      );
      expect(d.matched(400, close).sureId, 'a');
    });

    test('the ask scores (benchmark fit): 0.88 for cut-outs, 0.83 for box '
        'crops, the cut-out one the default', () {
      expect(ScanDecider.askScoreCutout, 0.88);
      expect(ScanDecider.askScoreBox, 0.83);
      expect(ScanDecider.defaultAskScore, ScanDecider.askScoreCutout);
    });

    test(
      'under the ask score nothing is asked, two looks or a strict pass',
      () {
        final d = ScanDecider(askScore: ScanDecider.askScoreBox);
        final under = MatchResult(
          top: const [MatchCandidate('a', 0.82), MatchCandidate('b', 0.5)],
          autoAdd: true,
        );
        for (var t = 0; t < 3000; t += 300) {
          expect(d.matched(t, under).sureId, isNull, reason: 'at $t');
        }
        final over = MatchResult(
          top: const [MatchCandidate('a', 0.84), MatchCandidate('b', 0.5)],
          autoAdd: true,
        );
        expect(ScanDecider(askScore: 0.83).matched(0, over).sureId, 'a');
      },
    );

    group('the live multi-look rule (3 looks, 0.03 ahead)', () {
      ScanDecider live() => ScanDecider(
        askScore: 0.88,
        askMargin: ScanDecider.defaultAskMargin,
        needed: ScanDecider.defaultNeeded,
      );
      MatchResult look(String a, double s1, String b, double s2) => MatchResult(
        top: [MatchCandidate(a, s1), MatchCandidate(b, s2)],
        autoAdd: false,
      );

      test('the same mug on 3 looks asks on the third', () {
        final d = live();
        expect(d.matched(0, look('a', 0.9, 'b', 0.8)).sureId, isNull);
        expect(d.matched(200, look('a', 0.9, 'b', 0.8)).sureId, isNull);
        expect(d.matched(400, look('a', 0.9, 'b', 0.8)).sureId, 'a');
      });

      test('a tie with a twin never asks, the strip shows the pair', () {
        final d = live();
        ScanDecision last = d.matched(0, look('a', 0.92, 'b', 0.915));
        for (var t = 300; t <= 3000; t += 300) {
          final r = t ~/ 300 % 2 == 0
              ? look('a', 0.92, 'b', 0.915)
              : look('b', 0.92, 'a', 0.915);
          last = d.matched(t, r);
          expect(last.sureId, isNull, reason: 'at $t');
        }
        expect(last.strip.toSet().containsAll({'a', 'b'}), isTrue);
      });

      test('the 2011 phone looks of m-19 read as m-116 never ask', () {
        // Build 2011 phone log, 23:13:00-05: the owner's m-19 mug, box looks,
        // read as m-116 (top / second score; the second id was not logged).
        final d = live();
        const logged = [
          (0.579, 0.567),
          (0.753, 0.736),
          (0.763, 0.729),
          (0.701, 0.669),
          (0.704, 0.675),
          (0.694, 0.674),
          (0.702, 0.684),
          (0.688, 0.662),
          (0.682, 0.667),
          (0.678, 0.656),
          (0.684, 0.662),
        ];
        var t = 0;
        for (final (s1, s2) in logged) {
          expect(
            d.matched(t += 220, look('m-116', s1, 'm-19', s2)).sureId,
            isNull,
          );
        }
      });

      test('slow looks of a clear match ask; the strip does not cut in', () {
        // With the live cut a look can take a second: look 2 came after the
        // strip's wait and showed the strip, which stopped the loop before
        // look 3.
        final d = live();
        expect(d.matched(0, look('a', 0.9, 'b', 0.8)).strip, isEmpty);
        final second = d.matched(1100, look('a', 0.9, 'b', 0.8));
        expect(second.strip, isEmpty);
        expect(second.sureId, isNull);
        expect(d.matched(2200, look('a', 0.9, 'b', 0.8)).sureId, 'a');
      });

      test('a run that breaks under the bar still gets the strip', () {
        final d = live();
        d.matched(0, look('a', 0.9, 'b', 0.8));
        d.matched(1100, look('a', 0.9, 'b', 0.8));
        final r = d.matched(1300, look('a', 0.8, 'b', 0.7));
        expect(r.sureId, isNull);
        expect(r.strip, isNotEmpty);
      });

      MatchResult mine(String a, double s1, String b, double s2) => MatchResult(
        top: [MatchCandidate(a, s1, personal: true), MatchCandidate(b, s2)],
        autoAdd: false,
      );

      test('a look lifted by an own reference needs 0.92, not 0.88', () {
        final d = live();
        for (var t = 0; t <= 1000; t += 200) {
          expect(d.matched(t, mine('a', 0.91, 'b', 0.7)).sureId, isNull);
        }
        final e = live();
        e.matched(0, mine('a', 0.93, 'b', 0.7));
        e.matched(200, mine('a', 0.93, 'b', 0.7));
        expect(e.matched(400, mine('a', 0.93, 'b', 0.7)).sureId, 'a');
      });

      group('the cut-out own-reference rule (0.82, 0.15 ahead)', () {
        ScanDecider cut() => ScanDecider(
          askScore: ScanDecider.askScoreCutout,
          askMargin: ScanDecider.defaultAskMargin,
          personalAskScore: ScanDecider.personalAskScoreCutout,
          personalAskMargin: ScanDecider.personalAskMarginCutout,
          needed: ScanDecider.defaultNeeded,
        );

        test('the build 2015 re-scan of m-19 asks on the third look', () {
          // Phone log, 23:19:26-30, after "own reference kept: m-19": top
          // m-19 (own reference) / second.
          const logged = [
            (0.821, 0.714),
            (0.789, 0.562),
            (0.847, 0.666),
            (0.841, 0.685),
            (0.831, 0.655),
          ];
          final d = cut();
          final sure = <String?>[];
          var t = 0;
          for (final (s1, s2) in logged) {
            sure.add(d.matched(t += 220, mine('m-19', s1, 'm-116', s2)).sureId);
          }
          expect(sure, [null, null, null, null, 'm-19']);
        });

        test('the build 2015 case at 23:19:27: two near looks do not bring '
            'the strip before the run that asks', () {
          // Phone log, 23:19:25-29 (ms from the first look). The strip came
          // after the two near misses and stopped the loop.
          final d = cut();
          d.matched(0, look('m-106', 0.222, 'm-133', 0.211));
          d.matched(221, look('m-133', 0.191, 'm-106', 0.191));
          final first = d.matched(1485, mine('m-19', 0.821, 'm-116', 0.714));
          final second = d.matched(1682, mine('m-19', 0.789, 'm-116', 0.562));
          expect(first.strip, isEmpty);
          expect(second.strip, isEmpty);
          expect(
            d.matched(3308, mine('m-19', 0.847, 'm-116', 0.666)).sureId,
            isNull,
          );
          expect(
            d.matched(3526, mine('m-19', 0.841, 'm-116', 0.685)).sureId,
            isNull,
          );
          expect(
            d.matched(3759, mine('m-19', 0.831, 'm-116', 0.655)).sureId,
            'm-19',
          );
        });

        test('near looks that never pass hold the strip back at most 3 '
            'looks', () {
          final d = cut();
          final strips = <bool>[];
          for (var t = 0; t <= 2000; t += 400) {
            strips.add(
              d.matched(t, mine('m-19', 0.8, 'm-116', 0.7)).strip.isNotEmpty,
            );
          }
          // Looks at 0, 400, 800 hold; 1200 is the 4th: the strip comes.
          expect(strips, [false, false, false, true, true, true]);
        });

        test('a near look of a catalog match does not hold the strip', () {
          final d = cut();
          d.matched(0, look('a', 0.8, 'b', 0.6));
          expect(d.matched(1100, look('a', 0.8, 'b', 0.6)).strip, isNotEmpty);
        });

        test('a lead of 0.12 over the twin never asks', () {
          final d = cut();
          for (var t = 0; t <= 3000; t += 200) {
            expect(
              d.matched(t, mine('m-19', 0.9, 'm-116', 0.78)).sureId,
              isNull,
            );
          }
        });

        test('a catalog look still needs 0.88', () {
          final d = cut();
          for (var t = 0; t <= 3000; t += 200) {
            expect(d.matched(t, look('a', 0.86, 'b', 0.5)).sureId, isNull);
          }
        });
      });

      test('an m-19 reference on an m-116 look at 0.91 asks nothing', () {
        final d = live();
        for (var t = 0; t <= 3000; t += 200) {
          expect(d.matched(t, mine('m-19', 0.91, 'm-116', 0.8)).sureId, isNull);
        }
      });

      test('an m-19 reference at 0.93 with m-116 at 0.91 shows both in the '
          'strip, no card', () {
        final d = live();
        ScanDecision last = d.matched(0, mine('m-19', 0.93, 'm-116', 0.91));
        for (var t = 300; t <= 3000; t += 300) {
          last = d.matched(t, mine('m-19', 0.93, 'm-116', 0.91));
          expect(last.sureId, isNull, reason: 'at $t');
        }
        expect(last.strip.take(2), ['m-19', 'm-116']);
      });

      test('under the score floor nothing is asked', () {
        final d = live();
        for (var t = 0; t < 3000; t += 200) {
          expect(d.matched(t, look('a', 0.87, 'b', 0.5)).sureId, isNull);
        }
      });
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
    test('shows the top 3 once the same mug led 2 looks, 1 s apart', () {
      final d = ScanDecider();
      expect(d.matched(0, unsure('a')).strip, isEmpty);
      expect(d.matched(400, unsure('a')).strip, isEmpty, reason: '< 1 s');
      final last = d.matched(1100, unsure('a', ['b', 'c', 'd']));
      expect(last.strip, ['a', 'b', 'c']);
    });

    test('changing guesses show nothing', () {
      final d = ScanDecider();
      for (var t = 0; t < 6000; t += 300) {
        final id = t ~/ 300 % 2 == 0 ? 'a' : 'b';
        expect(d.matched(t, unsure(id)).strip, isEmpty, reason: 'at $t');
      }
    });

    test('a low score (a finger, an unknown thing) shows nothing', () {
      final d = ScanDecider();
      final low = MatchResult(
        top: const [MatchCandidate('a', 0.4), MatchCandidate('b', 0.3)],
        autoAdd: false,
      );
      for (var t = 0; t < 6000; t += 300) {
        expect(d.matched(t, low).strip, isEmpty);
      }
    });

    test('is frozen once it shows: other frames do not change it', () {
      final d = ScanDecider();
      d.matched(0, unsure('a'));
      d.matched(1100, unsure('a'));
      for (var t = 1400; t < 4000; t += 300) {
        final r = d.matched(t, unsure(t ~/ 300 % 2 == 0 ? 'q' : 'z', ['r']));
        expect(r.strip, ['a', 'b', 'c'], reason: 'at $t');
      }
    });

    test('goes after 1 s of empty, and on pause', () {
      final d = ScanDecider();
      d.matched(0, unsure('a'));
      d.matched(1100, unsure('a'));
      expect(d.empty(1500).strip, isNotEmpty);
      expect(d.empty(2600).strip, isEmpty);
      d.matched(3000, unsure('a'));
      d.matched(4100, unsure('a'));
      expect(d.strip, isNotEmpty);
      d.pause();
      expect(d.strip, isEmpty);
      expect(d.matched(4400, unsure('a')).strip, isEmpty, reason: 'new run');
    });

    test('a moving frame does not restart the clock', () {
      final d = ScanDecider();
      d.matched(0, unsure('a'));
      d.unsteady();
      expect(d.matched(1100, unsure('a')).strip, isNotEmpty);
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
