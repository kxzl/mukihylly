import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/logic/scan_decider.dart';

/// A frame that counts toward a run (over the run score, well ahead) but
/// does not pass the one-look rule or the strict auto-add rule by itself.
MatchResult sure(String id, [List<String> more = const ['x', 'y']]) =>
    MatchResult(
      top: [
        MatchCandidate(id, 0.76),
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

MatchResult look(String a, double s1, String b, double s2) => MatchResult(
  top: [MatchCandidate(a, s1), MatchCandidate(b, s2)],
  autoAdd: false,
);

/// A look whose top mug was lifted by the user's own reference.
MatchResult mine(String a, double s1, String b, double s2) => MatchResult(
  top: [MatchCandidate(a, s1, personal: true), MatchCandidate(b, s2)],
  autoAdd: false,
);

void main() {
  test('after a "No", the best-scoring of the other mugs comes first', () {
    final decider = ScanDecider()..refuse('a');
    // The matcher's order is not the order of the scores: a weak own
    // reference put 'b' second.
    const result = MatchResult(
      top: [
        MatchCandidate('a', 0.8),
        MatchCandidate('b', 0.55, personal: true),
        MatchCandidate('c', 0.7),
      ],
      autoAdd: false,
    );
    decider.matched(0, result);
    final decision = decider.matched(1200, result);
    expect(decision.strip.first, 'c');
  });

  test('the bars that differ follow the kind of look; the others do not', () {
    final d = ScanDecider();
    void bars(double score, double margin, double strip) {
      expect(d.personalAskScore, score);
      expect(d.personalAskMargin, margin);
      expect(d.stripScore, strip);
      expect(d.oneLookScore, ScanDecider.defaultOneLookScore);
      expect(d.askScore, ScanDecider.defaultAskScore);
    }

    d.looksAre(cutout: true);
    bars(0.82, 0.15, 0.55);
    d.looksAre(cutout: false);
    bars(0.92, 0.03, 0.6);
  });

  group('a sure mug', () {
    test('needs the same mug on two analysed frames in a row', () {
      final d = ScanDecider();
      expect(d.matched(0, sure('a')).sureId, isNull);
      expect(d.matched(400, sure('a')).sureId, 'a');
    });

    test('the run counts from the run score and margin, not under', () {
      const at = ScanDecider.defaultAskScore;
      const ahead = ScanDecider.defaultAskMargin + 0.001;
      final d = ScanDecider();
      expect(d.matched(0, look('a', at, 'b', at - ahead)).sureId, isNull);
      expect(d.matched(400, look('a', at, 'b', at - ahead)).sureId, 'a');
      final e = ScanDecider();
      e.matched(0, look('a', at - 0.01, 'b', 0.5));
      expect(e.matched(400, look('a', at - 0.01, 'b', 0.5)).sureId, isNull);
      final f = ScanDecider();
      f.matched(0, look('a', 0.77, 'b', 0.75));
      expect(f.matched(400, look('a', 0.77, 'b', 0.75)).sureId, isNull);
    });

    test('the rules (fit of 2026-12-21): one look at 0.78 and 0.04 ahead, '
        'two looks at 0.74 and 0.03, own reference 0.82 and 0.15 (cut-out) '
        'or 0.92 and 0.03 (box)', () {
      expect(ScanDecider.defaultOneLookScore, 0.78);
      expect(ScanDecider.defaultOneLookMargin, 0.04);
      expect(ScanDecider.defaultAskScore, 0.74);
      expect(ScanDecider.defaultAskMargin, 0.03);
      expect(ScanDecider.defaultNeeded, 2);
      expect(ScanDecider.personalAskScoreCutout, 0.82);
      expect(ScanDecider.personalAskMarginCutout, 0.15);
      expect(ScanDecider.defaultPersonalAskScore, 0.92);
      expect(ScanDecider.defaultPersonalAskMargin, 0.03);
    });

    test(
      'a strict pass under the run score asks nothing; over it, at once',
      () {
        final d = ScanDecider();
        final under = MatchResult(
          top: const [MatchCandidate('a', 0.73), MatchCandidate('b', 0.5)],
          autoAdd: true,
        );
        for (var t = 0; t < 3000; t += 300) {
          expect(d.matched(t, under).sureId, isNull, reason: 'at $t');
        }
        final over = MatchResult(
          top: const [MatchCandidate('a', 0.75), MatchCandidate('b', 0.5)],
          autoAdd: true,
        );
        expect(ScanDecider().matched(0, over).sureId, 'a');
      },
    );

    group('ask first', () {
      ScanDecider cut() => ScanDecider(
        personalAskScore: ScanDecider.personalAskScoreCutout,
        personalAskMargin: ScanDecider.personalAskMarginCutout,
      );

      test('one look at 0.78 and 0.04 ahead asks at once', () {
        expect(
          ScanDecider().matched(0, look('a', 0.78, 'b', 0.74)).sureId,
          'a',
        );
      });

      test('one look close to the second (under 0.04) waits for a second '
          'look', () {
        final d = ScanDecider();
        expect(d.matched(0, look('a', 0.85, 'b', 0.815)).sureId, isNull);
        expect(d.matched(300, look('a', 0.85, 'b', 0.815)).sureId, 'a');
      });

      test('build 2019, 12:30:18-20: the owner\'s m-17 asks on its first '
          'clear look', () {
        // Phone log (live cut-out): top / second score. The strip came on
        // the next look; the card only 5.3 s later, after a pick taught the
        // phone.
        final d = cut();
        final out = [
          d.matched(0, look('o-mini', 0.720, 'm-17', 0.704)),
          d.matched(900, look('o-mini', 0.703, 'm-17', 0.693)),
          d.matched(1301, look('m-17', 0.719, 'o-mini', 0.699)),
          d.matched(1599, look('o-mini', 0.744, 'm-17', 0.736)),
          d.matched(1870, look('m-17', 0.790, 'o-mini', 0.744)),
        ];
        expect(
          [for (final r in out) r.sureId],
          [null, null, null, null, 'm-17'],
        );
        // (The log has no second mug ids; the strip's timing is not tested
        // here.)
      });

      test('build 2015, 22:59:53: m-19 asks on the second look', () {
        final d = cut();
        expect(
          d.matched(0, look('m-19', 0.756, 'm-116', 0.683)).sureId,
          isNull,
        );
        expect(
          d.matched(405, look('m-19', 0.766, 'm-116', 0.718)).sureId,
          'm-19',
        );
      });

      test('the m-17 look read as its mini twin never asks', () {
        // Build 2019: the mini scored 0.720 to 0.744, 0.008 to 0.016 ahead.
        final d = cut();
        var t = 0;
        for (final (s1, s2) in const [
          (0.720, 0.704),
          (0.703, 0.693),
          (0.744, 0.736),
          (0.744, 0.736),
        ]) {
          expect(
            d.matched(t += 300, look('o-mini', s1, 'm-17', s2)).sureId,
            isNull,
          );
        }
      });

      test('a tie with a twin never asks, the strip shows the pair', () {
        final d = ScanDecider();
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
        final d = ScanDecider();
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

      test('slow looks of a run ask; the strip does not cut in', () {
        // With the live cut a look can take a second: the second look comes
        // after the strip's wait, and must ask, not show the strip.
        final d = ScanDecider();
        expect(d.matched(0, look('a', 0.76, 'b', 0.7)).strip, isEmpty);
        final second = d.matched(1100, look('a', 0.76, 'b', 0.7));
        expect(second.strip, ['a', 'b']);
        expect(second.sureId, 'a');
      });

      test('a run that breaks under the bar still gets the strip', () {
        final d = ScanDecider();
        d.matched(0, look('a', 0.76, 'b', 0.7));
        final r = d.matched(1100, look('a', 0.72, 'b', 0.65));
        expect(r.sureId, isNull);
        expect(r.strip, isNotEmpty);
      });

      test('a look lifted by an own reference needs 0.92 (box), on one '
          'look', () {
        final d = ScanDecider();
        for (var t = 0; t <= 1000; t += 200) {
          expect(d.matched(t, mine('a', 0.91, 'b', 0.7)).sureId, isNull);
        }
        expect(ScanDecider().matched(0, mine('a', 0.93, 'b', 0.7)).sureId, 'a');
      });

      test('an own-reference look never counts toward the catalog run', () {
        // Build 2019, 12:30:32-37: an m-17 reference lifted the look of
        // another mug to 0.79-0.82, 0.003-0.036 ahead.
        final d = cut();
        var t = 0;
        for (final (s1, s2) in const [
          (0.809, 0.777),
          (0.810, 0.776),
          (0.806, 0.787),
          (0.822, 0.789),
          (0.813, 0.789),
        ]) {
          expect(
            d.matched(t += 200, mine('m-17', s1, 'm-19', s2)).sureId,
            isNull,
          );
        }
      });

      group('the cut-out own-reference rule (0.82, 0.15 ahead)', () {
        test('build 2019: the re-scan after a pick asks on the first look', () {
          final d = cut();
          expect(
            d.matched(0, mine('m-17', 0.959, 'm-37', 0.752)).sureId,
            'm-17',
          );
        });

        test('the build 2015 re-scan of m-19 asks on the first passing '
            'look', () {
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
          expect(sure, [null, null, 'm-19', null, null]);
        });

        test('the build 2015 case at 23:19:27: two near looks do not bring '
            'the strip before the look that asks', () {
          final d = cut();
          d.matched(0, look('m-106', 0.222, 'm-133', 0.211));
          d.matched(221, look('m-133', 0.191, 'm-106', 0.191));
          final first = d.matched(1485, mine('m-19', 0.821, 'm-116', 0.714));
          final second = d.matched(1682, mine('m-19', 0.789, 'm-116', 0.562));
          expect(first.strip, isEmpty);
          expect(second.strip, isEmpty);
          expect(
            d.matched(3308, mine('m-19', 0.847, 'm-116', 0.666)).sureId,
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

        test('a catalog look that does not count does not hold the strip', () {
          final d = cut();
          d.matched(0, look('a', 0.77, 'b', 0.75));
          expect(d.matched(1100, look('a', 0.77, 'b', 0.75)).strip, isNotEmpty);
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
      });

      test('an m-19 reference on an m-116 look at 0.91 asks nothing', () {
        final d = ScanDecider();
        for (var t = 0; t <= 3000; t += 200) {
          expect(d.matched(t, mine('m-19', 0.91, 'm-116', 0.8)).sureId, isNull);
        }
      });

      test('an m-19 reference at 0.93 with m-116 at 0.91 shows both in the '
          'strip, no card', () {
        final d = ScanDecider();
        ScanDecision last = d.matched(0, mine('m-19', 0.93, 'm-116', 0.91));
        for (var t = 300; t <= 3000; t += 300) {
          last = d.matched(t, mine('m-19', 0.93, 'm-116', 0.91));
          expect(last.sureId, isNull, reason: 'at $t');
        }
        expect(last.strip.take(2), ['m-19', 'm-116']);
      });

      test('under the run score nothing is asked', () {
        final d = ScanDecider();
        for (var t = 0; t < 3000; t += 200) {
          expect(d.matched(t, look('a', 0.73, 'b', 0.5)).sureId, isNull);
        }
      });
    });

    test('one frame that passes the strict rule asks at once', () {
      final d = ScanDecider();
      final r = d.matched(0, strict('a'));
      expect(r.sureId, 'a');
      expect(r.strip, ['a', 'x']);
    });

    test('shows that look\'s top 3 at once, best first', () {
      final r = ScanDecider().matched(0, sure('a', ['b', 'c', 'd']));
      expect(r.strip, isEmpty, reason: 'one look of the run');
      final d = ScanDecider()..matched(0, sure('a', ['b', 'c', 'd']));
      final second = d.matched(300, sure('a', ['b', 'c', 'd']));
      expect(second.strip, ['a', 'b', 'c']);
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

    test('is in cool-down once the user has picked it, not before', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      expect(d.matched(400, sure('a')).sureId, 'a');
      expect(d.blocked, isNull);
      d.dealtWith('a');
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
      d.dealtWith('a');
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
      expect(d.matched(1200, sure('a')).pill, ScanPill.looking);
      d.dealtWith('a');
      expect(d.matched(1600, sure('a')).pill, ScanPill.done);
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
      d.dealtWith('a');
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

  group('the next mug after one the phone was taught (build 2019)', () {
    ScanDecider added() => ScanDecider(
      personalAskScore: ScanDecider.personalAskScoreCutout,
      personalAskMargin: ScanDecider.personalAskMarginCutout,
    )..dealtWith('m-17', taught: true);

    test('is asked about on its first clear look', () {
      final d = added();
      // 12:30:29-31: m-17 still stands there, then m-19 comes.
      for (final (t, s1, s2) in const [
        (0, 0.990, 0.754),
        (200, 0.987, 0.752),
        (1000, 0.989, 0.752),
        (1200, 0.986, 0.759),
        (1400, 0.978, 0.744),
      ]) {
        final r = d.matched(t, mine('m-17', s1, 'm-19', s2));
        expect(r.pill, ScanPill.done, reason: 'at $t');
      }
      expect(
        d.matched(2750, look('m-19', 0.788, 'm-17', 0.715)).sureId,
        'm-19',
      );
    });

    test('is not taken for the last one when that is barely ahead: the strip '
        'comes, without a question about the last one', () {
      final d = added();
      // 12:30:32-38, were m-17 first in every look.
      ScanDecision? r;
      var t = 0;
      for (final (s1, s2) in const [
        (0.809, 0.780),
        (0.810, 0.781),
        (0.793, 0.775),
        (0.806, 0.787),
        (0.789, 0.787),
      ]) {
        r = d.matched(t += 300, look('m-17', s1, 'm-19', s2));
        expect(r.pill, ScanPill.looking);
        expect(r.sureId, isNull);
      }
      expect(r!.strip, ['m-19']);
      expect(d.blocked, 'm-17');
    });

    test('a learned mug keeps the question its catalog score alone asks', () {
      MatchResult lifted(double catalog, {bool auto = false}) => MatchResult(
        top: [
          MatchCandidate('a', 0.9, personal: true, catalogScore: catalog),
          const MatchCandidate('b', 0.7),
        ],
        autoAdd: auto,
      );
      expect(ScanDecider().matched(0, lifted(0.79)).sureId, 'a');
      expect(ScanDecider().asksOnOneLook(lifted(0.79)), isTrue);
      // The run rule: two looks.
      final d = ScanDecider();
      expect(d.matched(0, lifted(0.75)).sureId, isNull);
      expect(d.matched(400, lifted(0.75)).sureId, 'a');
      // The strict rule: one.
      expect(ScanDecider().matched(0, lifted(0.75, auto: true)).sureId, 'a');
      // Not sure on either score: no question.
      final e = ScanDecider();
      for (var t = 0; t < 4000; t += 400) {
        expect(e.matched(t, lifted(0.72)).sureId, isNull);
      }
    });

    test('a mug with no reference (a shutter photo, an automatic add) stays '
        'dealt with, however small the lead', () {
      final d = ScanDecider()..dealtWith('m-17');
      for (var t = 0; t < 4000; t += 300) {
        final r = d.matched(t, look('m-17', 0.80, 'o-mini', 0.795));
        expect(r.pill, ScanPill.done);
        expect(r.strip, isEmpty);
      }
    });

    test('the lead is over the best of the rest, not over the second in the '
        'list', () {
      // m-17 is second only through a weak reference; b is the real rival.
      final d = ScanDecider();
      final r = MatchResult(
        top: const [
          MatchCandidate('a', 0.80),
          MatchCandidate('m-17', 0.60),
          MatchCandidate('b', 0.79),
        ],
        autoAdd: false,
      );
      for (var t = 0; t < 900; t += 300) {
        expect(d.matched(t, r).sureId, isNull);
      }
    });
  });

  group('a mug that was turned down', () {
    test('stays blocked but the pill does not say it was dealt with', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      d.matched(400, sure('a'));
      d.dealtWith('a');
      expect(d.matched(600, sure('a')).pill, ScanPill.done);
      d.refuse('a');
      final next = d.matched(800, sure('a'));
      expect(next.sureId, isNull);
      expect(next.pill, isNot(ScanPill.done));
      expect(d.blocked, 'a');
    });

    test('scan again on the same mug always leads to the other candidates', () {
      // Second and third are far under the strip's floor: the mug that was
      // turned down still says that a mug is there.
      final d = ScanDecider();
      d.matched(0, strict('a'));
      d.refuse('a');
      d.pause();
      MatchResult again() => MatchResult(
        top: const [
          MatchCandidate('a', 0.97),
          MatchCandidate('b', 0.4),
          MatchCandidate('c', 0.3),
        ],
        autoAdd: true,
      );
      expect(d.matched(1000, again()).strip, isEmpty);
      final r = d.matched(2100, again());
      expect(r.sureId, isNull);
      expect(r.strip, ['b', 'c']);
    });

    test('a second "No" does not bring the first mug back', () {
      final d = ScanDecider();
      final both = look('a', 0.95, 'b', 0.85);
      expect(d.matched(0, both).sureId, 'a');
      d.refuse('a');
      d.pause();
      expect(d.matched(400, both).sureId, 'b');
      d.refuse('b');
      d.pause();
      for (var t = 800; t < 9000; t += 400) {
        expect(d.matched(t, both).sureId, isNull, reason: 'at $t');
      }
    });

    test('the time a strip stood frozen is not time away', () {
      final d = ScanDecider();
      final a = look('a', 0.9, 'b', 0.7);
      expect(d.matched(0, a).sureId, 'a');
      d.refuse('a');
      d.pause();
      // One look has the other on top and the strip comes; the user reads it.
      d.matched(1000, a);
      expect(d.matched(2000, look('b', 0.7, 'a', 0.69)).strip, isNotEmpty);
      d.pause();
      expect(d.matched(7000, a).sureId, isNull);
    });

    test('is free again after an empty outline of 1.5 s', () {
      final d = ScanDecider();
      d.matched(0, strict('a'));
      d.refuse('a');
      d.empty(500);
      d.empty(2100);
      expect(d.refused, isEmpty);
      expect(d.matched(2400, strict('a')).sureId, 'a');
    });

    test('a mug that was added says it was dealt with', () {
      final d = ScanDecider();
      d.matched(0, sure('a'));
      d.matched(400, sure('a'));
      d.dealtWith('a');
      expect(d.matched(800, sure('a')).pill, ScanPill.done);
    });
  });

  group('the user picked another mug than the app was sure of', () {
    test('both stay dealt with while the camera reads the first', () {
      final d = ScanDecider()..dealtWith('b', read: 'a');
      for (var t = 0; t < 6000; t += 300) {
        final r = d.matched(t, t.isEven ? strict('a') : strict('b'));
        expect(r.sureId, isNull, reason: 'at $t');
        expect(r.pill, ScanPill.done);
      }
      d.empty(7000);
      d.empty(8600);
      expect(d.matched(9000, strict('a')).sureId, 'a');
    });

    test('a third mug is not held back, and a turn down forgets the first', () {
      final d = ScanDecider()..dealtWith('b', read: 'a');
      expect(d.matched(0, strict('c')).sureId, 'c');
      final e = ScanDecider()..dealtWith('b', read: 'a');
      e.refuse('b');
      expect(e.matched(0, strict('a')).sureId, 'a');
    });
  });

  group('a phone that learned the pick', () {
    MatchResult top(List<(String, double)> mugs) => MatchResult(
      top: [for (final (id, s) in mugs) MatchCandidate(id, s)],
      autoAdd: false,
    );

    ScanDecider picked() =>
        ScanDecider()..dealtWith('b', taught: true, read: 'a');

    test('one empty frame or other mug does not let the sure mug go', () {
      for (final blip in [
        (ScanDecider d) => d.empty(300),
        (ScanDecider d) => d.matched(300, top([('c', 0.6)])),
      ]) {
        final d = picked();
        blip(d);
        expect(d.matched(600, strict('a')).pill, ScanPill.done);
        // The count starts over.
        blip(d);
        expect(d.matched(900, strict('a')).pill, ScanPill.done);
      }
    });

    test('two do, and the picked mug stays dealt with', () {
      final d = picked()
        ..empty(300)
        ..empty(700);
      expect(d.matched(1100, strict('b')).pill, ScanPill.done);
      final e = picked()
        ..empty(300)
        ..empty(700);
      expect(e.matched(1100, strict('a')).sureId, 'a');
    });

    test('turning a mug down keeps the one dealt with', () {
      final d = picked()..turnDown('c');
      expect(d.blocked, 'b');
      expect(d.refused, {'c'});
      expect(d.matched(0, strict('b')).pill, ScanPill.done);
    });

    test('a turn down of another mug forgets that the blocked one was '
        'taught', () {
      final d = picked()..refuse('c');
      // Barely ahead: only a taught mug reads as "not it" then.
      expect(
        d.matched(0, top([('c', 0.92), ('d', 0.91), ('e', 0.5)])).sureId,
        'd',
      );
    });
  });
}
