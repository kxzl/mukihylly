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
    this.awayMs = 1500,
    this.unsureMs = 1000,
    this.stripGoneMs = 1000,
    this.askScore = defaultAskScore,
    this.stripScore = defaultStripScore,
  });

  /// The lowest top score a look may have to count toward the strip. Lower
  /// (a hand, a finger, an unknown thing) shows nothing.
  static const double defaultStripScore = 0.5;

  /// See [defaultStripScore].
  final double stripScore;
  String? _unsureId;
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
    _unsureRun = 0;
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
    if (result.top.first.score >= askScore) {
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
      _unsureRun = _unsureId == id ? _unsureRun + 1 : 1;
      _unsureId = id;
    } else {
      _unsureId = null;
      _unsureRun = 0;
    }
    if (_strip.isEmpty &&
        _unsureRun >= needed &&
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
    _unsureRun = 0;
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
