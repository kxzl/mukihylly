import 'dart:math' as math;

import 'mug_matcher.dart';

/// What the status pill of the live scan says.
enum ScanPill {
  /// Nothing in the outline: "Fit a mug in the outline".
  fit,

  /// The picture moves or is blurry: "Hold still".
  hold,

  /// A mug is in the outline and being looked up: "Looking...".
  looking,

  /// The mug that was just dealt with is still in the outline.
  done,
}

/// What the scan loop should do after one more look.
class ScanDecision {
  const ScanDecision({required this.pill, this.sureId, this.strip = const []});

  final ScanPill pill;

  /// Set once, on the look that made the app sure of this mug: [strip] then
  /// shows at once, with this mug first.
  final String? sureId;

  /// The mugs of the strip (best first, up to 3), or none.
  final List<String> strip;
}

/// The rules of the live scan, with no camera, clock or widget in them: each
/// look at a frame is fed in with the time it was taken, and the answer says
/// what to show and whether a mug is sure.
///
/// - List first (owner, 2026-12-30): a mug is sure, and the strip of that
///   look's top 3 shows at once, as soon as one look passes the one-look rule
///   ([oneLookScore], [oneLookMargin] ahead of the second mug), or the same
///   top mug passes the run rule ([askScore], [askMargin]) on [needed] looks
///   in a row, or one look passes the matcher's strict auto-add rule. A look
///   lifted by the user's own reference ([MatchCandidate.personal]) is sure on
///   one look at [personalAskScore] and [personalAskMargin]; its catalog score
///   ([MatchCandidate.catalogScore]) still counts by the catalog's own rules.
///   A moving or blurry frame starts no look but does not break the run; an
///   empty outline does. Nothing is ever added without a tap.
/// - The margin is to the second mug, twins included: two near twins (the
///   same print in two sizes) are never sure; the strip shows both.
/// - After a mug was dealt with it is blocked until the outline has been empty,
///   or has shown another mug, for [awayMs] without the mug between.
/// - With no sure mug, the same top mug at [stripScore] or more on [needed]
///   looks in a row, at least [unsureMs] after the first, puts that look's
///   top 3 in the strip. Until then nothing is shown: no changing guesses.
///   A strip, sure or not, is frozen (owner, 2026-12-19: a finger over the
///   mug made it change many times a second); the scan screen stops looking
///   until the user picks, asks for more, or scans again ([pause]). Only an
///   empty outline for [stripGoneMs] clears it here.
class ScanDecider {
  ScanDecider({
    this.needed = defaultNeeded,
    this.askScore = defaultAskScore,
    this.askMargin = defaultAskMargin,
    this.oneLookScore = defaultOneLookScore,
    this.oneLookMargin = defaultOneLookMargin,
    this.personalAskScore = defaultPersonalAskScore,
    this.personalAskMargin = defaultPersonalAskMargin,
    this.stripLooks = 2,
    this.awayMs = 1500,
    this.unsureMs = 1000,
    this.stripGoneMs = 1000,
    this.stripScore = defaultStripScore,
  });

  /// The lowest top score a look may have to count toward the strip. Lower
  /// (a hand, a finger, an unknown thing) shows nothing.
  static const double defaultStripScore = 0.5;

  /// The strip floor for cut-out looks: from 0.5 to 0.55 hides it for 6 more
  /// of 39 non-catalog mugs (35 to 29) and keeps 201 of the 205 real photos
  /// whose mug is in the top 5 (was 203). Benchmark, mug-only catalog.
  static const double stripScoreCutout = 0.55;

  /// The strip floor for box-crop looks: 0.6 hides it for 7 more of 39
  /// non-catalog mugs (26 to 19) and keeps 188 of 192 (was 190).
  static const double stripScoreBox = 0.6;

  /// See [defaultStripScore].
  double stripScore;

  /// The looks from now on are cut-outs, or box crops: the bars that differ
  /// between them follow. The screen changes over when a phone turns out to
  /// have no cut-out, or gets it after all.
  void looksAre({required bool cutout}) {
    personalAskScore = cutout
        ? personalAskScoreCutout
        : defaultPersonalAskScore;
    personalAskMargin = cutout
        ? personalAskMarginCutout
        : defaultPersonalAskMargin;
    stripScore = cutout ? stripScoreCutout : stripScoreBox;
  }

  String? _unsureId;
  Set<String> _unsurePair = const {};
  int? _nearSince;
  int _nearRun = 0;
  int _unsureRun = 0;

  /// The one-look rule (owner, 2026-12-21: "if confidence is high enough just
  /// present 'is this right' right away"). A wrong question costs one tap
  /// ("No" shows the strip), so the target is at least 90% right questions,
  /// not the 2% cap of the old auto-confirm bar (0.88 on 3 looks, which on
  /// the phone came 5 to 15 s late). Fitted 2026-12-21 on the real-photo
  /// benchmark (DINOv2-224, mug-only catalog, 315 looks of which 39 are of
  /// mugs not in the catalog; a twin or a non-catalog mug counts as wrong):
  /// 0.78 and 0.04 ahead ask on 21% of cut-out looks with 94% right, 12% of
  /// box looks with 95% right. On the phone (builds 2012 to 2019, live
  /// cut-out) it asks on the first look for the owner's m-17 and m-19 and
  /// never for the m-17 look read as its mini twin (0.744, 0.008 ahead).
  static const double defaultOneLookScore = 0.78;
  static const double defaultOneLookMargin = 0.04;

  /// See [defaultOneLookScore].
  final double oneLookScore;
  final double oneLookMargin;

  /// The run rule: the same top mug on [defaultNeeded] looks in a row, each at
  /// least 0.74 and 0.03 ahead of the second. With the one-look rule, on
  /// pairs of looks of one scene (a real photo and its camera-degraded copy,
  /// 122 pairs): asks on 30% (cut-out) and 17% (box) of scenes, 97% and 95%
  /// right; on the synthetic set (868 pairs) 94%, 100% right. The phone's
  /// m-19 of build 2015 (0.756 and 0.766, 0.07 and 0.05 ahead) asks on the
  /// second look.
  static const double defaultAskScore = 0.74;
  static const double defaultAskMargin = 0.03;
  static const int defaultNeeded = 2;

  /// The looks in a row the run rule needs.
  final int needed;

  /// How far ahead of the second mug (twins included) a look's top mug must
  /// be to count toward the run. A tie (two near twins) never asks; the strip
  /// shows them instead.
  final double askMargin;

  /// The ask score for a look whose top mug was lifted by the user's own
  /// reference ([MatchCandidate.personal]), on one look. Higher than
  /// [oneLookScore]: on the real-photo benchmark, a photo used as a reference
  /// for another photo of the same mug passed 0.92 in 17% (cut-out) to 36%
  /// (box) of pairs, twin pairs never (6 of 66 passed 0.88) and other mugs
  /// never (0 of 86,960). Fitted per pair, so one look is enough.
  double personalAskScore;

  static const double defaultPersonalAskScore = 0.92;
  static const double defaultPersonalAskMargin = 0.03;

  /// How far a look lifted by the user's own reference must be ahead of the
  /// second mug (twins included) to ask.
  double personalAskMargin;

  /// The own-reference rule for cut-out looks (MUKI_LIVE_SEG): a score of
  /// 0.82 or more and 0.15 ahead of every other mug. Fitted on the real-photo
  /// benchmark (one photo as the reference, another as the look; the lead
  /// over the catalog's best other mug): 0 passes of 66 twin pairs, 76,122
  /// other-mug pairs and 10,212 non-catalog pairs, 28% of 264 same-mug pairs.
  /// A lead of 0.12 lets one twin pair pass. On the phone (build 2019) the
  /// owner's re-scans of m-17 and m-19 scored 0.85 to 0.99 at leads of 0.17
  /// to 0.26: the question on the first look. Box looks keep 0.92 and 0.03:
  /// at 0.82 and 0.15, 6 other-mug pairs passed there.
  static const double personalAskScoreCutout = 0.82;

  /// A look lifted by the user's own reference that misses the rule by a
  /// little (score within [nearSlack] of [personalAskScore], lead at least
  /// half of [personalAskMargin]) holds the strip back: the strip stops the
  /// loop, and the next look would likely ask (phone, build 2015, 23:19:27).
  /// The hold ends after [nearLooks] such looks or [nearMs], so the strip
  /// always comes in the end.
  static const double nearSlack = 0.06;

  /// The least score of an own reference, and its least lead over every other
  /// mug's catalog score, to take first place in a look ([MugIndex.search]):
  /// the near rule above, never less than [stillMargin] ahead. Refit of
  /// 2026-12-21 on the real-photo benchmark, for every reference photo and
  /// every photo of another, look-alike mug (catalog top 5): the taught mug
  /// took first place in 17.6% (cut-out) and 31.2% (box) of looks with any
  /// lift, 10.3% and 10.0% with this rule (9.9% and 9.6% are the catalog's
  /// own mistakes). The right mug stays in the strip as often as before when
  /// it is the next mug. The price: the taught mug itself, seen from another
  /// side, is in the strip less often, 78.3% instead of 89.1% (cut-out) and
  /// 87.0% instead of 89.1% (box), of only 46 pairs of 9 mugs.
  static double holdScore({required bool cutout}) =>
      (cutout ? personalAskScoreCutout : defaultPersonalAskScore) - nearSlack;
  static double holdMargin({required bool cutout}) => math.max(
    (cutout ? personalAskMarginCutout : defaultPersonalAskMargin) / 2,
    stillMargin,
  );

  /// How far ahead a mug that the phone has a reference of must be to count
  /// as "still the mug that was just dealt with". Same refit: the next,
  /// look-alike mug was taken for the last one in 17.6% (cut-out) and 31.2%
  /// (box) of looks, now 1.1% and 1.0%. The price: a mug left standing whose
  /// next look is much worse (the benchmark's blurred copies) is known again
  /// in 81% and 89%, before 95% and 98%; the phone's own looks at a mug left
  /// standing (build 2019) scored 0.955 or more, 0.2 ahead: all known.
  static const double stillMargin = 0.03;
  static const int nearLooks = 3;
  static const int nearMs = 1500;
  static const double personalAskMarginCutout = 0.15;

  /// How many looks in a row the strip needs (same top mug, or the same two
  /// mugs swapping places).
  final int stripLooks;

  /// See [defaultAskScore].
  final double askScore;
  final int awayMs;
  final int unsureMs;

  /// How long the outline must be empty before the strip goes.
  final int stripGoneMs;

  String? _streakId;
  int _streak = 0;
  String? _blocked;
  int? _awaySince;
  int? _steadySince;
  int? _emptySince;

  /// The time of the newest empty or unsteady frame: a result for a frame
  /// older than that is stale (the mug may be gone) and is dropped.
  int _lastBadAt = -1;

  /// The mugs turned down ([refuse]) while this one is in the outline: never
  /// sure of or shown first again until the outline has been empty, or has shown
  /// another mug, for [awayMs]; the scan goes on with the other candidates.
  final Set<String> _refused = {};

  /// What the camera read this mug as, when the user said it is another one
  /// ([dealtWith]): blocked with it.
  String? _read;

  /// The empty frames and looks led by another mug since the last look at the
  /// blocked one or at [_read].
  int _otherRun = 0;

  /// True when the phone has a reference of the blocked mug: a look at it is
  /// then clear, and an unclear one is more likely the next mug.
  bool _taught = false;
  List<String> _strip = const [];

  /// The mug the newest sure strip came for.
  String? _sureOf;
  ScanPill _pill = ScanPill.fit;

  /// True when one look is enough to be sure of its top mug: the one-look
  /// rule, the own-reference rule, or the matcher's strict rule.
  bool asksOnOneLook(MatchResult result) {
    if (result.top.isEmpty) return false;
    final top = result.top.first;
    return _oneLook(top, _best(result.top.skip(1))) ||
        (result.autoAdd && top.score >= askScore);
  }

  // The score of a look lifted by the user's own reference has its own rule:
  // the catalog bars do not hold for it. They do for its catalog score.
  bool _oneLook(MatchCandidate top, double second) =>
      (top.personal &&
          top.score >= personalAskScore &&
          top.score - second >= personalAskMargin) ||
      _catalog(top, second, oneLookScore, oneLookMargin);

  static bool _catalog(
    MatchCandidate top,
    double second,
    double score,
    double margin,
  ) {
    final s = top.personal ? top.catalogScore : top.score;
    return s != null && s >= score && s - second >= margin;
  }

  /// The mug that is blocked now, or null.
  String? get blocked => _blocked;

  /// The mugs turned down for what is in the outline now.
  Set<String> get refused => _refused;

  ScanPill get pill => _pill;

  /// The strip as it is now.
  List<String> get strip => _strip;

  /// The picture moves or is too blurry to look at, at [at] (when known).
  /// No look starts on such a frame, but the run of matches and a look under
  /// way stand: a hand-held phone moves all the time, and a mug that was
  /// swapped shows up as another top mug anyway (on the owner's phone,
  /// 2026-12-19, breaking the run here dropped most looks). [at] is kept for
  /// callers; only an empty outline makes older looks stale. Says "Hold still"
  /// only when nothing else is being said.
  ScanDecision unsteady([int? at]) {
    if (_pill == ScanPill.fit) _pill = ScanPill.hold;
    return _decision();
  }

  /// True while the mug just dealt with counts as going away: only another
  /// look, before [awayMs] or after, says whether it is.
  bool get leaving => _awaySince != null;

  /// Nothing (a mug) in the outline at [at].
  ScanDecision empty(int at) {
    if (at > _lastBadAt) _lastBadAt = at;
    _streakId = null;
    _streak = 0;
    _steadySince = null;
    _unsureId = null;
    _unsurePair = const {};
    _unsureRun = 0;
    _nearSince = null;
    _nearRun = 0;
    final since = _emptySince ??= at;
    if (at - since >= stripGoneMs) _strip = const [];
    _noteAway(at);
    _noteOther();
    _pill = ScanPill.fit;
    return _decision();
  }

  /// The matcher's [result] for a steady frame taken at [at].
  ScanDecision matched(int at, MatchResult result) {
    // A look takes a moment; if the outline went empty or the picture moved
    // since the frame it was made from, its answer is about the past.
    if (at < _lastBadAt) return _decision();
    if (result.top.isEmpty) return empty(at);
    _emptySince = null;
    final seen = result.top.first;
    var unclear = false;
    if (seen.mugId == _blocked ||
        seen.mugId == _read ||
        _refused.contains(seen.mugId)) {
      final since = _awaySince;
      if (since != null && at - since >= awayMs) {
        _free();
      } else {
        // A mug the phone was taught scores far ahead while it stands there.
        // Barely ahead, this is most likely the next mug: go on without the
        // last one, and leave its cool-down as it is.
        unclear =
            _taught &&
            seen.mugId == _blocked &&
            seen.score - _best(result.top.skip(1)) < stillMargin;
        if (!unclear) _awaySince = null;
        if (seen.mugId == _read || seen.mugId == _blocked && !unclear) {
          _otherRun = 0;
        }
        if (!unclear && !_refused.contains(seen.mugId)) {
          // Still the mug that was just dealt with.
          _streakId = null;
          _streak = 0;
          _steadySince = null;
          _strip = const [];
          _pill = ScanPill.done;
          return _decision();
        }
      }
    } else {
      _noteAway(at);
      _noteOther();
    }
    // A mug that was turned down is left out: the look goes on with the next
    // ones, so it always leads to a strip.
    final others = _refused.isEmpty && !unclear
        ? result.top
        : [
            for (final c in result.top)
              if (!_refused.contains(c.mugId) &&
                  !(unclear && c.mugId == _blocked))
                c,
          ];
    // With mugs left out, the best of the rest leads, whatever order the
    // matcher had them in.
    if (others.length > 1 && others.length < result.top.length) {
      var best = 0;
      for (var i = 1; i < others.length; i++) {
        if (others[i].score > others[best].score) best = i;
      }
      others.insert(0, others.removeAt(best));
    }
    final list = others.isEmpty ? result.top : others;
    final id = list.first.mugId;
    final strict = result.autoAdd && id == seen.mugId;
    _steadySince ??= at;
    String? sure;
    // The best of the rest, not the second in the list: a mug that a weak own
    // reference put second keeps its lower catalog score.
    final second = _best(list.skip(1));
    final top = list.first.score;
    final margin = top - second;
    final mine = list.first.personal;
    final oneLook = _oneLook(list.first, second);
    final counts = oneLook || _catalog(list.first, second, askScore, askMargin);
    if (counts && !unclear && others.isNotEmpty) {
      _streak = _streakId == id ? _streak + 1 : 1;
      _streakId = id;
      // A frame that also passes the strict auto-add rule is enough by
      // itself, like a one-look pass (owner, 2026-12-19: recognise the mug
      // as soon as it is visible).
      if (oneLook || _streak >= needed || strict) sure = id;
    } else {
      _streakId = null;
      _streak = 0;
    }
    // Sure: the strip comes now, without the wait of the unsure rule. It is
    // not dealt with yet: the user says which of the three it is.
    // Said once: the strip that came for this mug stands.
    if (sure != null && (_strip.isEmpty || _sureOf != sure)) {
      _sureOf = sure;
      _streakId = null;
      _streak = 0;
      _steadySince = null;
      _strip = [for (final c in list.take(3)) c.mugId];
      _pill = ScanPill.looking;
      return _decision(sureId: sure);
    }
    _pill = ScanPill.looking;
    // The floor is for the look as a whole: a mug that was turned down still
    // says that there is a mug.
    if (seen.score >= stripScore) {
      // Two near twins may swap places from look to look: the same pair
      // counts as the same answer.
      final pair = {
        id,
        if (list.length > 1 && margin < askMargin) list[1].mugId,
      };
      final same =
          // With a mug turned down any two looks do: the user has seen
          // guesses already.
          (_refused.isNotEmpty && _unsureId != null) ||
          _unsureId == id ||
          (_unsurePair.length == 2 &&
              pair.length == 2 &&
              _unsurePair.containsAll(pair));
      _unsureRun = same ? _unsureRun + 1 : 1;
      _unsureId = id;
      _unsurePair = pair;
    } else {
      _unsureId = null;
      _unsurePair = const {};
      _unsureRun = 0;
      _nearSince = null;
      _nearRun = 0;
    }
    // A look that counts toward the run never brings the unsure strip: the
    // strip stops the live loop, so the look that would be sure never ran
    // (review of #157). A run that is still building waits for its look.
    final near =
        mine &&
        top >= personalAskScore - nearSlack &&
        margin >= personalAskMargin / 2;
    if (near) {
      _nearSince ??= at;
      _nearRun++;
    } else {
      _nearSince = null;
      _nearRun = 0;
    }
    final holding = near && _nearRun <= nearLooks && at - _nearSince! <= nearMs;
    if (_strip.isEmpty &&
        _streak == 0 &&
        !holding &&
        _unsureRun >= stripLooks &&
        at - _steadySince! >= unsureMs) {
      _sureOf = null;
      _strip = [for (final c in list.take(3)) c.mugId];
    }
    return _decision();
  }

  /// [mugId] is not what is in the outline ("Scan again", "None of these"):
  /// like [refuse], but the mug that was dealt with stays blocked, as [mugId]
  /// may be a misread look of it.
  void turnDown(String mugId) {
    _refused.add(mugId);
    _awaySince = null;
  }

  /// A phone that learned the pick tells the two mugs apart once the outline
  /// has shown something else: [needed] times, as one missed or misread look
  /// of the same mug must not bring its strip back.
  void _noteOther() {
    if (!_taught || _read == null) return;
    if (++_otherRun >= needed) _read = null;
  }

  /// [mugId] is turned down (Undo, or a mug the catalog does not have): the
  /// app is not sure of it again, the pill does not say it was dealt with, and
  /// the next looks go on without it.
  void refuse(String mugId) {
    if (_blocked != mugId) _taught = false;
    _blocked = mugId;
    _read = null;
    _refused.add(mugId);
    _awaySince = null;
    if (_pill == ScanPill.done) _pill = ScanPill.fit;
  }

  /// The user said which mug this is (a pick in the strip, the search or a
  /// list, or a photo): [mugId] is in cool-down, so it is not offered again
  /// while it stays in the outline. [taught]: the phone has a reference of
  /// this look ([stillMargin]). [read]: the mug the app was sure the camera
  /// saw, when the user picked another one. It is blocked with [mugId]: the
  /// phone's new reference leads only when far enough ahead. A phone that was
  /// [taught] lets [read] go once the outline was empty or showed another mug
  /// ([_noteOther]), so a real [read] that comes next is not left out.
  void dealtWith(String mugId, {bool taught = false, String? read}) {
    _blocked = mugId;
    _read = read == mugId ? null : read;
    _otherRun = 0;
    _taught = taught;
    _refused.clear();
    _awaySince = null;
    pause();
  }

  /// A pause (a card or sheet was open, the app went away): the run and the
  /// steady clock start over; the cool-down stays. The time of the pause does
  /// not count as time away: nothing was looked at.
  void pause() {
    _awaySince = null;
    _unsureId = null;
    _unsurePair = const {};
    _unsureRun = 0;
    _nearSince = null;
    _nearRun = 0;
    _emptySince = null;
    _streakId = null;
    _streak = 0;
    _steadySince = null;
    _strip = const [];
  }

  void _noteAway(int at) {
    if (_blocked == null && _refused.isEmpty) return;
    final since = _awaySince ??= at;
    if (at - since >= awayMs) _free();
  }

  static double _best(Iterable<MatchCandidate> list) =>
      list.fold(0.0, (best, c) => math.max(best, c.score));

  void _free() {
    _blocked = null;
    _read = null;
    _taught = false;
    _refused.clear();
    _awaySince = null;
  }

  ScanDecision _decision({String? sureId}) =>
      ScanDecision(pill: _pill, sureId: sureId, strip: _strip);
}
