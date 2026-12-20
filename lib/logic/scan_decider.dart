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

  /// Set once: the same mug passed the matcher's auto-add rule on enough
  /// analysed frames in a row. The screen then asks "is this the mug?" (or adds
  /// it, when the owner chose automatic adds), and the mug is in cool-down.
  final String? sureId;

  /// The mugs of the "unsure" strip (best first, up to 3), or none.
  final List<String> strip;
}

/// The rules of the live scan, with no camera, clock or widget in them: each
/// look at a frame is fed in with the time it was taken, and the answer says
/// what to show and whether a mug is sure.
///
/// - A mug is sure at once when one analysed frame passes the matcher's
///   auto-add rule, or when it is the top mug on [needed] analysed frames in a
///   row, each scoring at least [askScore]. A moving or blurry frame starts
///   no look but does not break the run; an empty outline does. Sure opens the question "Is this the right mug?"; an automatic
///   add (setting) happens only for a frame that passed the strict rule (the
///   scan screen checks it).
/// - After a mug was dealt with it is blocked until the outline has been empty,
///   or has shown another mug, for [awayMs] without the mug between.
/// - With no sure mug, the same top mug at [stripScore] or more on [needed]
///   looks in a row, at least [unsureMs] after the first, puts that look's
///   top 3 in the strip. Until then nothing is shown: no changing guesses.
///   The strip is then frozen (owner, 2026-12-19: a finger over the mug made
///   it change many times a second); the scan screen stops looking until the
///   user picks, asks for more, or scans again ([pause]). Only an empty
///   outline for [stripGoneMs] clears it here.
class ScanDecider {
  ScanDecider({
    this.needed = 2,
    this.askMargin = 0,
    this.personalAskScore = defaultPersonalAskScore,
    this.personalAskMargin = defaultAskMargin,
    this.stripLooks = 2,
    this.awayMs = 1500,
    this.unsureMs = 1000,
    this.stripGoneMs = 1000,
    this.askScore = defaultAskScore,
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
  final double stripScore;
  String? _unsureId;
  Set<String> _unsurePair = const {};
  int? _nearSince;
  int _nearRun = 0;
  int _unsureRun = 0;

  /// The score from which the top mug counts toward a question even when the
  /// auto-add rule says no (too close to the second mug, a twin, or under its
  /// stricter limit T). The auto-add rule was fitted on product photos and
  /// almost never passed on live phone frames, so the question never came.
  /// The question is cheap to answer ("No" opens the list), and the same mug
  /// on two frames in a row is evidence of its own. Not tuned on phone frames
  /// yet: the diagnostics build logs every frame's top score.
  static const double defaultAskScore = askScoreCutout;

  /// The ask score for looks that match a segmented cut-out. Fitted on the
  /// benchmark of real photos (2026-12-19, DINOv2-224, 276 positive and 39
  /// negative looks): at 0.72, 38% of the mugs shown were wrong; at 0.88
  /// none were (22 shown). Refit against the mug-only catalog (#153): still
  /// 0.88 (20 shown, none wrong; 0.72: 40% wrong). Target: at most 2% wrong
  /// suggestions.
  static const double askScoreCutout = 0.88;

  /// The ask score for looks that match a box crop (no segmenter): the same
  /// fit on box crops gives 0.83 (22 shown, none wrong; 0.82: 1 of 29;
  /// mug-only catalog: 0.83, 18 shown, none wrong).
  static const double askScoreBox = 0.83;

  final int needed;

  /// How far ahead of the second mug (twins included) a look's top mug must
  /// be to count toward the question. A tie (two near twins) never asks; the
  /// strip shows them instead.
  final double askMargin;

  /// The ask score for a look whose top mug was lifted by the user's own
  /// reference ([MatchCandidate.personal]). Higher than [askScore]: on the
  /// real-photo benchmark, a photo used as a reference for another photo of
  /// the same mug passed 0.92 in 17% (cut-out) to 36% (box) of pairs, twin
  /// pairs never (6 of 66 passed 0.88) and other mugs never (0 of 86,960).
  final double personalAskScore;

  static const double defaultPersonalAskScore = 0.92;

  /// How far a look lifted by the user's own reference must be ahead of the
  /// second mug (twins included) to count toward the question.
  final double personalAskMargin;

  /// The own-reference rule for cut-out looks (MUKI_LIVE_SEG): a score of
  /// 0.82 or more and 0.15 ahead of every other mug. Fitted on the real-photo
  /// benchmark (one photo as the reference, another as the look; the lead
  /// over the catalog's best other mug): 0 passes of 66 twin pairs, 76,122
  /// other-mug pairs and 10,212 non-catalog pairs, 28% of 264 same-mug pairs.
  /// A lead of 0.12 lets one twin pair pass. On the phone (build 2015) the
  /// owner's m-19 re-scans scored 0.79 to 0.93 at leads of 0.11 to 0.23 and
  /// would have asked on the third look of a run. Box looks keep 0.92 and
  /// 0.03: at 0.82 and 0.15, 6 other-mug pairs passed there.
  static const double personalAskScoreCutout = 0.82;

  /// A look lifted by the user's own reference that misses the rule by a
  /// little (score within [nearSlack] of [personalAskScore], lead at least
  /// half of [personalAskMargin]) holds the strip back: the strip stops the
  /// loop, and the next looks would likely ask (phone, build 2015, 23:19:27).
  /// The hold ends after [nearLooks] such looks or [nearMs], so the strip
  /// always comes in the end.
  static const double nearSlack = 0.06;
  static const int nearLooks = 3;
  static const int nearMs = 1500;
  static const double personalAskMarginCutout = 0.15;

  /// How many looks in a row the strip needs (same top mug, or the same two
  /// mugs swapping places).
  final int stripLooks;

  /// The multi-look rule of the live scan (2026-12-19): the same top mug on 3
  /// looks in a row, each at least [askScoreCutout] and [defaultAskMargin]
  /// ahead of the second. Fitted on the real-photo benchmark and the
  /// synthetic set against the mug-only catalog: at 0.88 / 0.03, 0 of 17 and
  /// 0 of 565 looks that pass were wrong; at 0.78, 4 of 77 real photos were
  /// (5%), over the 2% cap. Repeated looks of one scene are not independent,
  /// so 3 looks do not lower that rate much; they stop a single odd look.
  static const int defaultNeeded = 3;
  static const double defaultAskMargin = 0.03;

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

  /// True when the blocked mug was turned down ("No"), not added.
  bool _dismissed = false;
  List<String> _strip = const [];
  ScanPill _pill = ScanPill.fit;

  /// The mug that is blocked now, or null.
  String? get blocked => _blocked;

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
    final id = result.top.first.mugId;
    if (_blocked != null) {
      if (id == _blocked) {
        final since = _awaySince;
        if (since != null && at - since >= awayMs) {
          _blocked = null;
          _awaySince = null;
          _dismissed = false;
        } else {
          // Still the mug that was just dealt with.
          _awaySince = null;
          _streakId = null;
          _streak = 0;
          _steadySince = null;
          _strip = const [];
          _pill = _dismissed ? ScanPill.fit : ScanPill.done;
          return _decision();
        }
      } else {
        _noteAway(at);
      }
    }
    _steadySince ??= at;
    String? sure;
    final second = result.top.length > 1 ? result.top[1].score : 0.0;
    final margin = result.top.first.score - second;
    final mine = result.top.first.personal;
    final bar = mine ? personalAskScore : askScore;
    final lead = mine ? personalAskMargin : askMargin;
    if (result.top.first.score >= bar && margin >= lead) {
      _streak = _streakId == id ? _streak + 1 : 1;
      _streakId = id;
      // A frame that also passes the strict auto-add rule is enough by
      // itself: the question comes on the first look (owner, 2026-12-19:
      // recognise the mug as soon as it is visible). Under the ask score
      // even a strict pass shows nothing: too many of those were wrong.
      if (_streak >= needed || result.autoAdd) sure = id;
    } else {
      _streakId = null;
      _streak = 0;
    }
    if (sure != null) {
      _blocked = sure;
      _dismissed = false;
      _awaySince = null;
      _streakId = null;
      _streak = 0;
      _steadySince = null;
      _strip = const [];
      _pill = ScanPill.done;
      return _decision(sureId: sure);
    }
    _pill = ScanPill.looking;
    if (result.top.first.score >= stripScore) {
      // Two near twins may swap places from look to look: the same pair
      // counts as the same answer.
      final pair = {
        id,
        if (result.top.length > 1 && margin < askMargin) result.top[1].mugId,
      };
      final same =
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
    // A look that counts toward the question never brings the strip: the
    // strip stops the live loop, so the look that would ask never ran
    // (review of #157). A run that is still building waits for its look.
    final near =
        mine &&
        result.top.first.score >= personalAskScore - nearSlack &&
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
      _strip = [for (final c in result.top.take(3)) c.mugId];
    }
    return _decision();
  }

  /// The blocked mug was turned down, not added: it stays blocked (it is not
  /// asked about again) but the pill does not say it was dealt with.
  void dismiss() {
    if (_blocked != null) _dismissed = true;
    if (_pill == ScanPill.done) _pill = ScanPill.fit;
  }

  /// A pause (a card or sheet was open, the app went away): the run and the
  /// steady clock start over; the cool-down stays.
  void pause() {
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
    if (_blocked == null) return;
    final since = _awaySince ??= at;
    if (at - since >= awayMs) {
      _blocked = null;
      _awaySince = null;
      _dismissed = false;
    }
  }

  ScanDecision _decision({String? sureId}) =>
      ScanDecision(pill: _pill, sureId: sureId, strip: _strip);
}
