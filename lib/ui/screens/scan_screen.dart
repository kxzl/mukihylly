import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../data/camera_gateway.dart';
import '../../data/capture_diagnostics.dart';
import '../../data/fake_mug_matcher.dart';
import '../../data/frame_analyzer.dart';
import '../../data/matcher_host.dart';
import '../../data/photo_pipeline.dart';
import '../../data/scan_adder.dart';
import '../../logic/camera_frame.dart';
import '../../logic/frame_gate.dart';
import '../../logic/mug_matcher.dart';
import '../../logic/outline_region.dart';
import '../../logic/rgba_image.dart';
import '../../logic/scan_decider.dart';
import '../../models/catalog.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../capture_scope.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../motion/motion_specs.dart';
import '../motion/page_turn.dart';
import '../pencil/pencil.dart';
import '../recognition_scope.dart';
import '../widgets/camera_parts.dart';
import '../widgets/camera_session.dart';
import '../widgets/catalog_mug_image.dart';
import '../widgets/diagnostics_panel.dart';
import '../widgets/mug_outline.dart';
import '../widgets/mug_picture.dart';
import '../widgets/suggested_price.dart';
import 'scan_summary_screen.dart';

/// Quick scan: the camera looks at the outline all the time, like a code
/// scanner. Fit one mug in the outline and hold still; the app cuts it out,
/// looks it up in the catalog and, when the same mug comes up on two analysed
/// frames in a row, asks "Is this the right mug?" with the user's cut-out next
/// to the catalog picture. Yes adds it (with its name, year, series and value
/// from the catalog, the user's own cut-out kept as the photo) and shows an
/// Undo chip; No shows the five likeliest to pick from, with "None of these".
/// With the setting "Add sure matches automatically" on, the question is
/// skipped. If the app is unsure for a few seconds, a strip of the three
/// likeliest mugs shows above the controls, to tap.
///
/// After a mug was dealt with, the same mug is not offered again until the
/// outline has been empty (or shown another mug) for a moment; coming back
/// after that asks "add another copy?" if it is already owned. The loop stops
/// while a card, sheet or question is open, while the app is in the
/// background and when the screen closes. The gallery button and a small
/// shutter stay as a second way in: one photo, the same checks, and the same
/// card for a sure match.
///
/// The camera lifecycle is the guided capture's ([CameraSession]); the live
/// frames come from the camera gateway; the cut-out and the bake are the "my
/// photo" pipeline's ([PhotoPipeline]). The rules of the loop are
/// [ScanDecider]'s and [FrameGate]'s.
class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    required this.services,
    required this.matcher,
    this.analyzer,
  });

  final CaptureServices services;
  final MugMatcher matcher;

  /// Looks at one camera frame. Null takes the real one ([LiveFrameAnalyzer]);
  /// a test gives its own.
  final FrameAnalyzer? analyzer;

  /// The least time between the starts of two analyses, on the frames' own
  /// clock.
  static const int minGapMs = 200;

  /// How many looks may be under way at once: the next frame's crop and cut
  /// run while the last one is matched ([FrameAnalyzer.readyForNext]).
  static const int maxLooks = 2;

  /// Opens the scan screen, if the phone has the photo services and a matcher
  /// ([RecognitionScope]); else nothing happens.
  static Future<void> open(BuildContext context) {
    final page = route(context);
    if (page == null) return Future.value();
    return Navigator.of(context).push<void>(page);
  }

  /// The route [open] pushes, or null when this phone cannot scan now.
  static Route<void>? route(BuildContext context) {
    final services = CaptureScope.of(context);
    final matcher = RecognitionScope.maybeOf(context);
    if (services == null || matcher == null) return null;
    return PageTurnRoute<void>(
      settings: const RouteSettings(name: '/scan'),
      builder: (_) => ScanScreen(services: services, matcher: matcher),
    );
  }

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

/// The card that asks "Is this the right mug?".
class _Confirm {
  const _Confirm(
    this.mug,
    this.result, {
    this.cutout,
    this.png,
    this.live,
    this.gallery = false,
  }) : assert(cutout != null || png != null);

  final Mug mug;
  final MatchResult result;

  /// The user's cut-out (the live loop) or the finished picture (a shutter
  /// or gallery photo). Shown on the card; kept as the mug's photo only with
  /// "Add with my photo".
  final RgbaImage? cutout;
  final Uint8List? png;

  /// The live look the card came from: "Add with my photo" cuts the photo
  /// again from its whole frame.
  final FrameMatched? live;

  /// A gallery photo: says nothing about the mug in the outline.
  final bool gallery;
}

class _ScanScreenState extends State<ScanScreen>
    with WidgetsBindingObserver, CameraSession<ScanScreen> {
  late final CameraGateway _camera = widget.services.camera();
  late final FrameAnalyzer _analyzer =
      widget.analyzer ??
      widget.services.frameAnalyzer?.call(widget.matcher) ??
      LiveFrameAnalyzer(
        segmenter: widget.services.pipeline.segmenter,
        matcher: widget.matcher,
      );

  @override
  CameraGateway get gateway => _camera;

  @override
  CaptureDiagnostics? get diagnostics => widget.services.diagnostics;

  ScanAdder? _adder;

  /// True while a photo is being cut out and looked up (the manual path).
  bool _working = false;

  /// True from the shutter tap until its photo is back, and while the gallery
  /// picker is open: no second scan may start in either.
  bool _shooting = false;
  bool _picking = false;

  /// True while the app finishes the bakes of this session's photos.
  bool _finishing = false;

  /// True once the screen is on its way out (close, back or Done).
  bool _leaving = false;

  /// True while a scan, a shot, the picker, the question, the card or the list
  /// holds the screen: the shutter, Gallery and Done wait, and the live loop
  /// stops.
  bool get _busy =>
      _working ||
      _shooting ||
      _picking ||
      _asking ||
      _finishing ||
      _confirm != null ||
      _choices != null ||
      _searching;

  /// Why the last scan added nothing, or null. It stays [noticeHold], or
  /// until a card, a list or a strip takes over; the camera's frames do not
  /// take it away.
  String? _notice;
  Timer? _noticeTimer;

  /// Why the live view does not look at frames, or null. Shown when there is
  /// no [_notice], until a look works.
  String? _offReason;

  /// How long a message stays: time to notice it and read two lines.
  static const Duration noticeHold = Duration(seconds: 8);

  /// The likely mugs to pick from, and what they are for, or null.
  List<Mug>? _choices;
  Uint8List? _choicePng;

  /// The picture of the list is a gallery photo ([_Confirm.gallery]).
  bool _choiceGallery = false;
  RgbaImage? _choiceCutout;

  /// The open "Is this the right mug?" card, or null.
  _Confirm? _confirm;

  /// True while the search of the catalog is open, and the match vector a
  /// pick there teaches (the live look it was opened from), if any.
  bool _searching = false;
  Float32List? _searchVector;

  /// True while the "another copy?" question is on screen.
  bool _asking = false;

  /// What this session added, oldest first.
  final List<ScanAdded> _added = [];

  /// The add the Undo chip is for, and its timer.
  ScanAdded? _undoable;
  Timer? _undoTimer;

  /// The match and the cut-out of the live look [_undoable] came from, for the
  /// list after Undo; null when it did not come from a card. Only the newest
  /// add's, without its camera frame (about 4 MB), and only while the chip
  /// shows.
  (MatchResult, RgbaImage)? _undoLook;

  /// Adds that were undone: their photo is never attached.
  final Set<ScanAdded> _undone = {};

  /// The photo bakes that run now.
  final Set<Future<void>> _bakes = {};

  int _seq = 0;

  Catalog? _catalogOf;
  Map<String, Mug> _byId = const {};

  // ---- the live loop

  final FrameGate _gate = FrameGate();
  final ScanDecider _decider = ScanDecider(
    oneLookScore:
        double.tryParse(const String.fromEnvironment('MUKI_ASK_SCORE')) ??
        ScanDecider.defaultOneLookScore,
    personalAskScore: kLiveSegmentation
        ? ScanDecider.personalAskScoreCutout
        : ScanDecider.defaultPersonalAskScore,
    personalAskMargin: kLiveSegmentation
        ? ScanDecider.personalAskMarginCutout
        : ScanDecider.defaultPersonalAskMargin,
    stripScore: kLiveSegmentation
        ? ScanDecider.stripScoreCutout
        : ScanDecider.stripScoreBox,
  );

  /// The ask rule for a shutter or gallery photo: the live loop's, with the
  /// own-reference bar of a cut-out (a photo is always cut out).
  static final ScanDecider _photoRule = ScanDecider(
    personalAskScore: ScanDecider.personalAskScoreCutout,
    personalAskMargin: ScanDecider.personalAskMarginCutout,
  );

  /// When the mug now in the outline was first looked at (wall clock), for
  /// the "first card at" diagnostic. Cleared by an empty outline and by an
  /// answer (a card, a strip, an add); a look at the mug that was just dealt
  /// with does not start it, so each mug has its own time.
  DateTime? _seenAt;

  /// The size of the view the outline is drawn in, from the last layout.
  Size? _view;
  bool _streamOn = false;
  bool _syncing = false;
  int _inFlight = 0;

  /// True while the live view does not look at frames: the camera would not
  /// stream, the phone cannot cut out, or the matcher keeps failing. It is
  /// tried again after [retryAfter], [maxRetries] times, and when the app
  /// comes back.
  bool _unavailable = false;
  Timer? _retryTimer;
  int _retries = 0;

  /// Looks that failed since the last one that was matched. Blurry and empty
  /// frames do not count either way: the matcher never saw them.
  int _failedLooks = 0;
  int _startFailures = 0;

  /// What needs time (Google Play fetching the cut-out model) may work a
  /// little later; what is really broken is not tried for ever.
  static const Duration retryAfter = Duration(seconds: 5);
  static const int maxRetries = 6;

  /// This many failed looks in a row stop the live view with a message.
  static const int maxFailedLooks = 3;
  bool _loggedView = false;

  /// True after a look found nothing new (no mug, or the mug just dealt with):
  /// the next looks wait for the outline to change, or for a slow recheck.
  bool _quiet = false;
  int _lastStart = -1000000;

  /// Counts pauses of the loop: an analysis that ends after a pause is dropped.
  int _epoch = 0;
  ScanPill _pill = ScanPill.fit;
  List<Mug> _strip = const [];

  /// The own reference kept for an add ([LearningMatcher.learn]), so an Undo
  /// drops it again.
  final Expando<(String, Float32List)> _learned = Expando('learned');

  /// The match vector of the live look the top 5 list came from, when it
  /// came from one: a pick there teaches the phone that mug.
  Float32List? _choiceVector;

  /// The match the frozen strip shows.
  MatchResult? _stripResult;
  FrameMatched? _lastMatched;

  /// The full-resolution cut of a sure mug, keyed by the live cut-out it
  /// stands in for: the photo that is kept is baked from it when it is ready
  /// and usable ([FrameAnalyzer.cutPhoto]), else from the live cut-out.
  final Expando<Future<RgbaImage?>> _sharper = Expando('sharper cut');

  /// When the gate values were last written to the readout: at most twice a
  /// second, so the log stays readable.
  int _gateLoggedAt = -1000000;

  /// True when the loop should be reading frames now.
  bool get _wantStream =>
      mounted && phase == CameraPhase.ready && !_busy && !_unavailable;

  late final Object _visit;

  @override
  void initState() {
    super.initState();
    _visit = widget.services.pipeline.enter();
    initCamera();
    // The segmenter and the matcher warm up while the user frames the first
    // mug (the first match on the phone took 600 ms, later ones 270).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(widget.services.pipeline.segmenter.warmUp());
      unawaited(_warmMatcher());
    });
  }

  /// Loads the on-device model before the first real look.
  Future<void> _warmMatcher() async {
    final m = widget.matcher;
    if (m is MatcherHost) await m.warmUp();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _adder ??= ScanAdder(
      store: CollectionScope.storeOf(context),
      photos: widget.services.photos,
      migrator: widget.services.migrator,
    );
  }

  @override
  void dispose() {
    _epoch++;
    _undoTimer?.cancel();
    _noticeTimer?.cancel();
    _retryTimer?.cancel();
    widget.services.pipeline.leave(_visit);
    unawaited(_analyzer.dispose());
    disposeCamera();
    super.dispose();
  }

  /// True from the camera's opening until it was zoomed for the scan: a
  /// camera opened again (after the app was away) starts unzoomed.
  bool _zoomDue = true;

  @override
  void cameraPhaseChanged() {
    if (phase == CameraPhase.opening) _zoomDue = true;
    if (phase == CameraPhase.ready && _zoomDue) {
      _zoomDue = false;
      unawaited(_camera.setZoom(ScanCamera.zoom));
    }
    _syncStream();
  }

  /// Stops the live looks and says why, for as long as they are off.
  void _stopLooking(String why) {
    _update(() {
      _unavailable = true;
      _offReason = why;
    });
    if (_retries >= maxRetries) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(retryAfter, () {
      if (!mounted) return;
      _retries++;
      _lookAgain();
    });
  }

  /// Tries the live looks again; the message stays until one works.
  void _lookAgain() {
    _failedLooks = 0;
    _startFailures = 0;
    _update(() => _unavailable = false);
  }

  /// A look worked: a message that said it did not is no longer true.
  void _looksWork() {
    _failedLooks = 0;
    _retries = 0;
    if (_offReason != null) setState(() => _offReason = null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed && _unavailable) {
      _retries = 0;
      _lookAgain();
    }
  }

  /// `setState`, then start or stop the live stream if what the screen holds
  /// changed.
  void _update(VoidCallback change) {
    if (!mounted) return;
    setState(change);
    _syncStream();
  }

  /// Brings the camera's stream in line with [_wantStream]: one start or stop
  /// at a time, the last wish wins.
  Future<void> _syncStream() async {
    if (_syncing) return;
    _syncing = true;
    try {
      while (_streamOn != _wantStream) {
        if (_wantStream) {
          _streamOn = true;
          _loggedView = false;
          try {
            await _camera.startFrames(_onFrame);
            _startFailures = 0;
          } catch (e) {
            diagnostics?.event('frames failed: $e');
            _streamOn = false;
            // A start that fails because the camera went away meanwhile (the
            // app paused, the screen closed) is not a failure of the camera:
            // the loop simply starts again when it is back. Only a camera that
            // is ready and refuses three times in a row stops the live view.
            if (mounted && phase == CameraPhase.ready && _wantStream) {
              if (++_startFailures >= 3) {
                _stopLooking(Strings.scanLiveFailed);
              } else {
                await Future<void>.delayed(const Duration(milliseconds: 300));
              }
            }
          }
        } else {
          _streamOn = false;
          _epoch++;
          _gate.reset();
          _decider.pause();
          if (mounted && (_pill != ScanPill.fit || _strip.isNotEmpty)) {
            setState(() {
              _pill = ScanPill.fit;
              _strip = const [];
            });
          }
          try {
            await _camera.stopFrames();
          } catch (e) {
            diagnostics?.event('stop frames failed: $e');
          }
        }
      }
    } finally {
      _syncing = false;
    }
  }

  Mug? _mug(String id) {
    final catalog = CatalogScope.of(context).catalog;
    if (catalog == null) return null;
    if (!identical(catalog, _catalogOf)) {
      _catalogOf = catalog;
      _byId = {for (final m in catalog.mugs) m.id: m};
    }
    return _byId[id];
  }

  // ------------------------------------------------------- the live frames

  void _onFrame(CameraFrame frame) {
    final view = _view;
    if (!_wantStream || !_streamOn || view == null) return;
    // The outline is mapped with the preview's own shape: that is what the
    // user sees it on. (The frame and the preview should have the same shape;
    // the first frame of a stream logs both.)
    final region = OutlineGeometry.outlineRegion(view, _camera.previewAspect);
    if (!_loggedView) {
      _loggedView = true;
      diagnostics?.event(
        'frame ${frame.width}x${frame.height} aspect '
        '${(frame.width / frame.height).toStringAsFixed(3)}, preview aspect '
        '${_camera.previewAspect.toStringAsFixed(3)}, view '
        '${view.width.round()}x${view.height.round()}, outline region '
        '${region.left.toStringAsFixed(2)},${region.top.toStringAsFixed(2)}'
        '..${region.right.toStringAsFixed(2)},${region.bottom.toStringAsFixed(2)}',
      );
    }
    final steady = _gate.isSteady(frame, region);
    final d = diagnostics;
    if (d != null && frame.atMs - _gateLoggedAt >= 500) {
      _gateLoggedAt = frame.atMs;
      d.set(
        'scan gate',
        'motion ${_gate.lastMotion.toStringAsFixed(1)} '
            '(< ${ScanGates.maxMotion}), spread '
            '${_gate.lastSpread.toStringAsFixed(1)} '
            '(>= ${ScanGates.minContrast}), steady $steady, '
            'looks $_inFlight, quiet $_quiet',
      );
    }
    // A strip on screen is frozen: nothing is looked at until the user picks,
    // asks for more or scans again.
    if (_strip.isNotEmpty) return;
    // A flat outline (nothing in it) needs no look: it only counts as empty.
    if (_gate.flat) {
      _seenAt = null;
      _apply(_decider.empty(frame.atMs));
      return;
    }
    if (!steady) {
      _apply(_decider.unsteady(frame.atMs));
      return;
    }
    if (_inFlight >= ScanScreen.maxLooks ||
        !_analyzer.readyForNext ||
        frame.atMs - _lastStart < ScanScreen.minGapMs) {
      return;
    }
    // After a look that found nothing new, only a changed outline, or the slow
    // recheck, starts the next one: a still desk or a mug left standing in the
    // outline does not keep the segmenter and the matcher busy.
    if (_quiet &&
        !_gate.changed &&
        frame.atMs - _lastStart < ScanGates.idleRecheckMs) {
      return;
    }
    _lastStart = frame.atMs;
    unawaited(_analyze(frame, region));
  }

  Future<void> _analyze(CameraFrame frame, FrameRegion region) async {
    final started = DateTime.now();
    _inFlight++;
    final epoch = _epoch;
    final FrameOutcome outcome;
    try {
      outcome = await _analyzer.analyze(frame, region);
    } finally {
      _inFlight--;
    }
    // A pause, a card or a close came meanwhile: this look is stale.
    if (!mounted || epoch != _epoch || !_wantStream) return;
    // A frame came, so the camera does stream.
    if (_offReason == Strings.scanLiveFailed) {
      setState(() => _offReason = null);
    }
    diagnostics?.set(
      'scan frame',
      '${outcome.runtimeType}: ${outcome.timings}',
    );
    switch (outcome) {
      case FrameBlurry(:final sharpness):
        diagnostics?.event(
          'live: blurry ${sharpness?.toStringAsFixed(3)} '
          '(< ${ScanGates.minSharpness})',
        );
        _apply(_decider.unsteady(frame.atMs));
      case FrameEmpty(:final why):
        diagnostics?.event('live: empty, $why');
        _seenAt = null;
        _apply(_decider.empty(frame.atMs));
      case FrameMatched():
        _looksWork();
        _lastMatched = outcome;
        final top = outcome.result.top;
        diagnostics?.event(
          'live: ${top.isEmpty ? 'none' : '${top.first.mugId} '
                    '${top.first.score.toStringAsFixed(3)}'}'
          '${top.length > 1 ? ' / ${top[1].score.toStringAsFixed(3)}' : ''} '
          'auto ${outcome.result.autoAdd} ${outcome.result.why ?? ''}',
        );
        final decision = _decider.matched(frame.atMs, outcome.result);
        final last = decision.pill == ScanPill.done && decision.sureId == null;
        _seenAt = last ? null : _seenAt ?? started;
        _apply(decision, outcome);
      case FrameUnavailable():
        _stopLooking(Strings.scanNoCutout);
      case FrameFailed(:final why):
        diagnostics?.event('live frame failed: $why');
        if (++_failedLooks >= maxFailedLooks) {
          _stopLooking(Strings.scanLiveBroken);
        }
    }
    // Nothing new in the outline (empty, or the mug just dealt with): look
    // less often until it changes.
    final pill = _decider.pill;
    // A smeared picture of a still scene (on the phone: an empty table,
    // sharpness 0.04, looked at five times a second) waits for a change too.
    _quiet =
        outcome is FrameBlurry ||
        ((outcome is FrameEmpty || outcome is FrameMatched) &&
            (pill == ScanPill.fit || pill == ScanPill.done));
    if (_quiet) _gate.mark();
  }

  /// Shows what [decision] says and acts on a sure mug.
  void _apply(ScanDecision decision, [FrameMatched? matched]) {
    final strip = [
      for (final id in decision.strip)
        if (_mug(id) case final Mug m) m,
    ];
    final sameStrip =
        strip.length == _strip.length &&
        [for (var i = 0; i < strip.length; i++) strip[i].id == _strip[i].id]
            .every((same) => same);
    final wasEmpty = _strip.isEmpty;
    if (decision.pill != _pill || !sameStrip) {
      // A strip that comes freezes: looks still under way are dropped.
      if (_strip.isEmpty && strip.isNotEmpty) {
        _epoch++;
        _stripResult = matched?.result;
      }
      setState(() {
        _pill = decision.pill;
        _strip = strip;
        if (strip.isNotEmpty) _notice = null;
      });
      if (diagnostics != null && !sameStrip) {
        final ids = [for (final m in strip) m.id].join(', ');
        diagnostics!.event(
          strip.isEmpty
              ? 'strip gone'
              : (wasEmpty ? 'strip shown: $ids' : 'strip changed: $ids'),
        );
        if (strip.isNotEmpty) _logFirst('strip');
      }
    }
    final sure = decision.sureId;
    if (sure == null || matched == null) return;
    final mug = _mug(sure);
    if (mug == null) {
      // The matcher knows a mug the loaded catalog does not: skip it (it is
      // blocked, so it is not offered again until it has been away).
      diagnostics?.event('matched mug $sure is not in the catalog');
      _decider.refuse(sure);
      setState(() => _pill = ScanPill.fit);
      return;
    }
    // The setting "Add sure matches automatically" adds at once, with the
    // catalog picture, only a frame that passed the strict auto-add rule; a
    // mug that is sure only by score (two frames over the ask score) asks.
    if (CollectionScope.of(context).settings.autoAddScans &&
        matched.result.autoAdd &&
        matched.result.top.first.mugId == sure) {
      unawaited(_addLive(mug, matched));
    } else {
      _ask(mug, matched);
    }
  }

  static bool _hasAlpha(RgbaImage image) {
    final px = image.pixels;
    for (var i = 3; i < px.length; i += 4) {
      if (px[i] != 255) return true;
    }
    return false;
  }

  /// Logs how long the mug in the outline waited for its first answer, and
  /// ends its time.
  void _logFirst(String what) {
    final seen = _seenAt;
    if (seen == null) return;
    diagnostics?.event(
      'first $what at ${DateTime.now().difference(seen).inMilliseconds} ms',
    );
    _seenAt = null;
  }

  void _ask(Mug mug, FrameMatched matched) {
    _logFirst('card');
    _holdUndo(true);
    _update(() {
      _notice = null;
      _confirm = _Confirm(
        mug,
        matched.result,
        cutout: matched.cutout,
        live: matched,
      );
    });
  }

  /// Adds [mug] from the live loop with the catalog picture, the screen busy
  /// meanwhile, once the style C bake of the cut-out says the same: the
  /// auto-add rule was fitted on bakes, the loop matches a faster picture.
  /// If the bake disagrees (another mug, or not sure), the card asks.
  Future<void> _addLive(Mug mug, FrameMatched matched) async {
    _logFirst('add');
    _update(() => _working = true);
    var sure = false;
    try {
      // A box-crop look has no cut-out to bake: cut the mug out of the
      // frame first, as for the user's own photo.
      var cut = matched.cutout;
      final frame = matched.frame;
      final region = matched.region;
      if (!_hasAlpha(cut) && frame != null && region != null) {
        cut = await _analyzer.cutPhoto(frame, region) ?? cut;
        // The cut can take seconds: a screen left meanwhile has cancelled
        // its bakes, so none may start now (review of #157).
        if (!mounted) return;
      }
      final r = await widget.services.pipeline.bakeCutout(
        cut,
        seedName: 'scan-check-${_seq++}',
      );
      if (r is PhotoReady && r.cutout) {
        final again = await widget.matcher.match(r.png);
        diagnostics?.event(
          'auto check on the bake: ${again.top.firstOrNull?.mugId} '
          'auto ${again.autoAdd}',
        );
        sure = again.autoAdd && again.top.firstOrNull?.mugId == mug.id;
      }
    } catch (e) {
      diagnostics?.event('auto check failed: $e');
    }
    if (!mounted) return;
    if (!sure) {
      _update(() => _working = false);
      _ask(mug, matched);
      return;
    }
    try {
      await _addMug(mug, live: matched);
    } finally {
      if (mounted) _update(() => _working = false);
    }
  }

  // ------------------------------------------------------------ a one-off scan

  Future<void> _shoot() async {
    if (_busy) return;
    _update(() => _shooting = true);
    try {
      final path = await takePhoto();
      if (path == null) return;
      if (!mounted) {
        // The screen closed during the shot: the file is ours to delete.
        unawaited(
          File(path).delete().then<void>((_) {}, onError: (Object _) {}),
        );
        return;
      }
      await _scan(File(path), ownsFile: true);
    } finally {
      if (mounted) {
        _update(() => _shooting = false);
        shotHandled();
      }
    }
  }

  Future<void> _pickFromGallery() async {
    if (_busy) return;
    _update(() => _picking = true);
    File? file;
    try {
      file = await widget.services.pickPhoto();
    } catch (e) {
      diagnostics?.event('gallery pick failed: $e');
    } finally {
      _update(() => _picking = false);
    }
    // Looked at again after the wait: something may have started meanwhile.
    if (file == null || !mounted || _busy) return;
    // The gallery file is the user's: never deleted here.
    await _scan(file, ownsFile: false);
  }

  /// The photo to cut-out, then to the matcher, then to the add or the list.
  Future<void> _scan(File photo, {required bool ownsFile}) async {
    _update(() {
      _working = true;
      _notice = null;
    });
    try {
      final result = await widget.services.pipeline.makeStandard(
        photo,
        seedName: 'scan-${_seq++}',
      );
      if (!mounted) return;
      switch (result) {
        case PhotoReady(:final png, :final cutout):
          // The matcher only knows the style C cut-out, not the print card.
          if (cutout) {
            await _match(png, gallery: !ownsFile);
          } else {
            _say(Strings.scanRefused);
          }
        case PhotoRefused():
          _say(Strings.scanRefused);
        case PhotoTimedOut():
          _say(Strings.scanSlow);
        case PhotoUnavailable():
          _say(Strings.scanNoCutout);
        case PhotoFailed():
          _say(Strings.scanCutoutFailed);
      }
    } catch (e) {
      // The pipeline promises never to throw; if it does, the screen lives on.
      diagnostics?.event('scan failed: $e');
      if (mounted) _say(Strings.scanCutoutFailed);
    } finally {
      if (ownsFile) {
        unawaited(photo.delete().then<void>((_) {}, onError: (Object _) {}));
      }
      _update(() => _working = false);
    }
  }

  void _say(String message) {
    _noticeTimer?.cancel();
    _noticeTimer = Timer(noticeHold, () {
      if (mounted) setState(() => _notice = null);
    });
    setState(() => _notice = message);
  }

  /// The manual path's answer: a sure match asks "Is this the right mug?" (or
  /// is added at once with the setting "Add sure matches automatically"), else
  /// the list.
  Future<void> _match(Uint8List png, {required bool gallery}) async {
    final MatchResult result;
    try {
      result = await widget.matcher.match(png);
    } catch (e) {
      diagnostics?.event('match failed: $e');
      if (mounted) _say(Strings.scanNoMatch);
      return;
    }
    if (!mounted) return;
    diagnostics?.event(
      'match: ${result.top.isEmpty ? 'none' : result.top.first.mugId} '
      'auto ${result.autoAdd} ${result.why ?? ''}',
    );
    final mugs = [
      for (final c in result.top.take(5))
        if (_mug(c.mugId) case final Mug m) m,
    ];
    if (mugs.isEmpty) {
      _say(Strings.scanNoMatch);
    } else if (_photoRule.asksOnOneLook(result) &&
        result.top.first.mugId == mugs.first.id) {
      if (result.autoAdd && CollectionScope.of(context).settings.autoAddScans) {
        await _addMug(mugs.first, gallery: gallery);
      } else {
        _holdUndo(true);
        _update(
          () => _confirm = _Confirm(
            mugs.first,
            result,
            png: png,
            gallery: gallery,
          ),
        );
      }
    } else {
      _update(() {
        _choices = mugs;
        _choicePng = png;
        _choiceGallery = gallery;
        _choiceCutout = null;
        _choiceVector = null;
      });
      _holdUndo(true);
    }
  }

  // ---------------------------------------------------------------- the add

  /// Adds [mug] with [png] as its photo; or, from the live loop, with [cutout]
  /// whose style C photo is baked in the background. For an owned mug asks
  /// first whether it is another copy. [learn] is the look to keep as the
  /// mug's own reference, unless the phone already knows it that well
  /// ([known], see [_knows]). [gallery]: from a gallery photo.
  Future<void> _addMug(
    Mug mug, {
    Uint8List? png,
    RgbaImage? cutout,
    FrameMatched? live,
    Float32List? learn,
    bool known = false,
    bool gallery = false,
  }) async {
    final adder = _adder!;
    // Whatever way it was picked, and also when the user keeps the one they
    // have: the mug is likely still in the outline and is not asked about
    // again until it has been away. A gallery photo is of another moment: the
    // mug in the outline keeps its cool-down.
    if (!gallery) {
      _decider.dealtWith(
        mug.id,
        taught: learn != null && widget.matcher is LearningMatcher,
      );
    }
    if (adder.store.readOnly) {
      // Nothing is saved in this session: an add would only look kept.
      _say(Strings.collectionLocked(moveFailed: adder.store.moveFailed));
      return;
    }
    if (adder.owns(mug.id)) {
      if (adder.atCopyLimit(mug.id)) {
        _say(Strings.scanCopyLimit(mug.localName));
        return;
      }
      _update(() => _asking = true);
      _holdUndo(true);
      final bool more;
      try {
        more = await showPencilConfirm(
          context,
          title: Strings.scanHaveTitle(mug.localName),
          message: Strings.scanHaveBody,
          confirmLabel: Strings.scanHaveYes,
          cancelLabel: Strings.scanHaveNo,
        );
      } finally {
        if (mounted) {
          _update(() => _asking = false);
          _holdUndo(false);
        }
      }
      if (!more || !mounted) return;
    }
    final added = await adder.add(mug.id, png);
    if (!mounted) return;
    unawaited(HapticFeedback.selectionClick());
    _armUndo();
    // The user said which mug this live look shows: the phone keeps the look
    // as that mug's own reference, so its next scan can reach the card.
    final m = widget.matcher;
    if (learn != null && m is LearningMatcher && !known) {
      _learned[added] = (mug.id, learn);
      unawaited((m as LearningMatcher).learn(mug.id, learn));
      diagnostics?.event('own reference kept: ${mug.id}');
    }
    _update(() {
      _added.add(added);
      _undoable = added;
      _undoLook = live == null ? null : (live.result, live.cutout);
    });
    if (cutout != null && !added.photoSaved) _bakeInBackground(added, cutout);
  }

  /// Bakes the user's own picture from [cutout] and attaches it to [added],
  /// while the loop goes on. An Undo before it is done drops it.
  void _bakeInBackground(ScanAdded added, RgbaImage cutout) {
    final adder = _adder!;
    late final Future<void> job;
    job = () async {
      try {
        final best = await _best(cutout);
        // A box-crop look is an opaque square: when the full cut failed too,
        // there is no cut-out of the user's photo to keep. Say so instead of
        // dropping it without a word (review of #157).
        if (!_hasAlpha(best)) {
          diagnostics?.event('own photo: no cut-out, catalog picture kept');
          if (mounted && !_undone.contains(added)) {
            _say(Strings.scanOwnPhotoFailed);
          }
          return;
        }
        final r = await widget.services.pipeline.bakeCutout(
          best,
          seedName: 'scan-${_seq++}',
        );
        if (r is! PhotoReady || !r.cutout || _undone.contains(added)) return;
        // The adder notes the photo on [added] itself. An Undo during the
        // save removes the file itself once the saved collection no longer
        // points at it (it waits for this save in the lock of the mug).
        await adder.attachPhoto(
          added,
          r.png,
          cancelled: () => _undone.contains(added),
        );
      } catch (e) {
        diagnostics?.event('photo bake failed: $e');
      }
    }();
    _bakes.add(job);
    unawaited(job.whenComplete(() => _bakes.remove(job)));
  }

  /// The full-resolution cut made for [cutout] ([_sharper]) when there is a
  /// usable one, else [cutout] itself.
  Future<RgbaImage> _best(RgbaImage cutout) async {
    final sharper = await (_sharper[cutout] ?? Future<RgbaImage?>.value());
    diagnostics?.set(
      'photo cut',
      sharper == null
          ? 'live ${cutout.width}x${cutout.height}'
          : 'full ${sharper.width}x${sharper.height} '
                '(live ${cutout.width}x${cutout.height})',
    );
    return sharper ?? cutout;
  }

  /// Starts the Undo chip's whole countdown over.
  void _armUndo() {
    _undoTimer?.cancel();
    // No clock while a screen reader is on.
    if (MediaQuery.maybeAccessibleNavigationOf(context) ?? false) return;
    _undoTimer = Timer(MotionSpecs.noteHoldUndo, _forgetUndo);
  }

  /// Holds the Undo chip's countdown while the question, the card or the list
  /// is on screen, so the chip never runs out behind them; when they close, it
  /// gets its full time again.
  void _holdUndo(bool hold) {
    if (_undoable == null) return;
    if (hold) {
      _undoTimer?.cancel();
    } else {
      _armUndo();
    }
  }

  void _forgetUndo() {
    if (!mounted || _undoable == null) return;
    setState(() => _undoable = null);
    _undoLook = null;
  }

  Future<void> _undo() async {
    final added = _undoable;
    if (added == null) return;
    _undoTimer?.cancel();
    _undone.add(added);
    setState(() {
      _undoable = null;
      _added.remove(added);
    });
    // The mug was not dealt with after all.
    if (_decider.blocked == added.mugId) _decider.refuse(added.mugId);
    // A wrong live add: the mug is likely still in the outline and blocked,
    // so the user gets the list of likely mugs at once, not a dead end.
    final look = _undoLook;
    _undoLook = null;
    if (look != null && !_busy) _openChoices(look.$1, cutout: look.$2);
    final learned = _learned[added];
    final m = widget.matcher;
    if (learned != null && m is LearningMatcher) {
      unawaited((m as LearningMatcher).unlearn(learned.$1, learned.$2));
    }
    await _adder!.undo(added);
  }

  // --------------------------------------------------------- card and sheets

  /// The vector of the live look card [c] came from, else null (a shutter or
  /// gallery picture is not what the live scan sees).
  static Float32List? _lookVector(_Confirm c) =>
      c.live != null ? c.result.vector : null;

  /// How near a look must be to one of [mug]'s own references to teach the
  /// phone nothing new: a near-copy would push out an older, more useful one
  /// (a mug keeps three).
  static const double knownScore = 0.95;

  static bool _knows(MatchResult result, Mug mug) => result.top.any(
    (c) => c.mugId == mug.id && c.personal && c.score >= knownScore,
  );

  /// "Yes, add" on the card.
  Future<void> _confirmYes() async {
    final c = _confirm;
    if (c == null) return;
    // The card closes and the screen stays busy in one step, so the camera
    // stream does not start and stop again around the add.
    _update(() {
      _confirm = null;
      _working = true;
    });
    _holdUndo(false);
    try {
      await _addMug(
        c.mug,
        live: c.live,
        learn: _lookVector(c),
        known: _knows(c.result, c.mug),
        gallery: c.gallery,
      );
    } finally {
      if (mounted) _update(() => _working = false);
    }
  }

  /// "Add with my photo" on the card: adds the mug with the user's own
  /// picture. From the live loop the mug is cut again from the whole frame,
  /// at full resolution, and baked in the background; a shutter or gallery
  /// photo is kept as it is.
  Future<void> _confirmOwn() async {
    final c = _confirm;
    if (c == null) return;
    _update(() {
      _confirm = null;
      _working = true;
    });
    _holdUndo(false);
    final live = c.live;
    final frame = live?.frame;
    final region = live?.region;
    final cutout = c.cutout;
    if (cutout != null && frame != null && region != null) {
      _sharper[cutout] = _analyzer.cutPhoto(frame, region);
    }
    try {
      await _addMug(
        c.mug,
        png: c.png,
        cutout: cutout,
        live: live,
        learn: _lookVector(c),
        known: _knows(c.result, c.mug),
        gallery: c.gallery,
      );
    } finally {
      if (mounted) _update(() => _working = false);
    }
  }

  /// "No" on the card: from the live loop, the strip of the next three
  /// likeliest mugs (not the one turned down), with "More" and "Search"; from
  /// a shutter or gallery photo, the list of the others.
  void _confirmNo() {
    final c = _confirm;
    if (c == null) return;
    if (!c.gallery) _decider.refuse(c.mug.id);
    // The question came from what the phone was taught: that was wrong, or it
    // would ask the same wrong question each time. The card's mug need not be
    // the look's first: one turned down before is left out.
    final m = widget.matcher;
    final look = c.result.vector;
    final taught = c.result.top.any((t) => t.mugId == c.mug.id && t.personal);
    if (look != null && taught && m is LearningMatcher) {
      unawaited((m as LearningMatcher).forget(c.mug.id, look));
      diagnostics?.event('own reference dropped: ${c.mug.id}');
    }
    final live = c.live;
    if (live == null) {
      _openChoices(
        c.result,
        cutout: c.cutout,
        png: c.png,
        gallery: c.gallery,
        except: {c.mug.id},
      );
      return;
    }
    final strip = [
      for (final m in c.result.top)
        if (!_decider.refused.contains(m.mugId))
          if (_mug(m.mugId) case final Mug mug) mug,
    ].take(3).toList();
    diagnostics?.event(
      'card no: ${c.mug.id}, strip ${[for (final m in strip) m.id].join(', ')}',
    );
    // Looks still under way are dropped: the strip is frozen.
    _epoch++;
    _lastMatched = live;
    _update(() {
      _confirm = null;
      _strip = strip;
      _stripResult = c.result;
      _pill = ScanPill.fit;
    });
    _holdUndo(false);
    if (strip.isEmpty) _openSearch();
  }

  /// The strip's "Search": the whole catalog by name.
  void _openSearch() {
    final m = _lastMatched;
    _searchVector = (_stripResult ?? m?.result)?.vector;
    _update(() {
      _strip = const [];
      _stripResult = null;
      _searching = true;
    });
    _holdUndo(true);
  }

  /// A mug picked in the search: added with the catalog picture, and the
  /// live look kept as that mug's own reference.
  Future<void> _pickFromSearch(Mug mug) async {
    final vector = _searchVector;
    _update(() {
      _searching = false;
      _searchVector = null;
      _working = true;
    });
    _holdUndo(false);
    try {
      await _addMug(mug, learn: vector);
    } finally {
      if (mounted) _update(() => _working = false);
    }
  }

  /// The search closed without a pick: back to the live loop.
  void _closeSearch() {
    _update(() {
      _searching = false;
      _searchVector = null;
    });
    _holdUndo(false);
  }

  /// The strip's "More": the top 5 of the look the strip came from, without
  /// what the user already said "No" to.
  void _more() {
    final m = _lastMatched;
    if (m == null) return;
    _openChoices(
      _stripResult ?? m.result,
      cutout: m.cutout,
      except: _decider.refused,
    );
  }

  /// The strip's "Scan again": the strip goes and the loop looks again.
  void _scanAgain() {
    _decider.pause();
    _seenAt = null;
    _gate.reset();
    _epoch++;
    _update(() {
      _strip = const [];
      _stripResult = null;
    });
  }

  void _openChoices(
    MatchResult result, {
    RgbaImage? cutout,
    Uint8List? png,
    bool gallery = false,
    Set<String> except = const {},
  }) {
    final mugs = [
      for (final c
          in result.top.where((c) => !except.contains(c.mugId)).take(5))
        if (_mug(c.mugId) case final Mug m) m,
    ];
    _update(() {
      _notice = null;
      _confirm = null;
      _strip = const [];
      _stripResult = null;
      _choices = mugs;
      _choicePng = png;
      _choiceGallery = gallery;
      _choiceCutout = cutout;
      // Only a live look (it has a cut-out): a shutter or gallery picture is
      // not what the live scan sees.
      _choiceVector = cutout != null ? result.vector : null;
    });
    _holdUndo(true);
  }

  /// A mug tapped in the strip.
  void _pickFromStrip(Mug mug) {
    final m = _lastMatched;
    if (m == null || _busy) return;
    unawaited(_addFromStrip(mug, m));
  }

  Future<void> _addFromStrip(Mug mug, FrameMatched m) async {
    final vector = (_stripResult ?? m.result).vector;
    _update(() {
      _strip = const [];
      _stripResult = null;
      _working = true;
    });
    try {
      await _addMug(mug, learn: vector);
    } finally {
      if (mounted) _update(() => _working = false);
    }
  }

  Future<void> _choose(Mug mug) async {
    final png = _choicePng;
    final cutout = _choiceCutout;
    final vector = _choiceVector;
    final gallery = _choiceGallery;
    if (png == null && cutout == null) return;
    _update(() {
      _choices = null;
      _choicePng = null;
      _choiceCutout = null;
      _choiceVector = null;
      _working = true;
    });
    _holdUndo(false);
    try {
      await _addMug(mug, learn: vector, gallery: gallery);
    } finally {
      _update(() => _working = false);
    }
  }

  void _noneOfThese() {
    _update(() {
      _choices = null;
      _choicePng = null;
      _choiceCutout = null;
      _choiceVector = null;
    });
    _holdUndo(false);
  }

  /// How long leaving waits for the user's own photos: a full-resolution cut
  /// may take up to its 8 s timeout, and bakes run one after another.
  static const Duration bakeWait = Duration(seconds: 20);

  /// Waits for the photos still being baked (up to [bakeWait]), with
  /// "finishing" shown, so a mug added with "my own photo" keeps it, then
  /// runs [then].
  Future<void> _afterBakes(VoidCallback then) async {
    // One way out only: a second tap on X (or Done) while the first waits for
    // the bakes must not pop a second route.
    if (_leaving) return;
    _leaving = true;
    if (_bakes.isNotEmpty) {
      _update(() => _finishing = true);
      try {
        await Future.wait(_bakes.toList())
            .timeout(bakeWait, onTimeout: () => const []);
      } catch (_) {
        // A failed bake is noted by the bake itself.
      }
    }
    if (mounted) then();
  }

  void _close() => unawaited(_afterBakes(() => Navigator.of(context).pop()));

  void _done() {
    if (_added.isEmpty) return _close();
    unawaited(
      _afterBakes(() {
        final added = List<ScanAdded>.of(_added);
        Navigator.of(context).pushReplacement(
          PageTurnRoute<void>(
            settings: const RouteSettings(name: '/scan/done'),
            builder: (_) => ScanSummaryScreen(added: added),
          ),
        );
      }),
    );
  }

  // ---------------------------------------------------------------- the view

  /// The text of the status pill and whether it is the "working" one, or null
  /// for no pill.
  (String, bool)? get _status {
    if (_asking || _confirm != null || _choices != null || _searching) {
      return null;
    }
    if (_working) return (Strings.scanLooking, true);
    final notice = _notice ?? _offReason;
    if (notice != null) return (notice, false);
    if (phase != CameraPhase.ready) return null;
    return switch (_pill) {
      ScanPill.fit => (Strings.scanHint, false),
      ScanPill.hold => (Strings.scanHold, false),
      ScanPill.looking => (Strings.scanSearching, true),
      ScanPill.done => (Strings.scanNext, false),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    // Reading the catalog here rebuilds the screen when it loads.
    CatalogScope.of(context);
    final busy = _busy;
    final status = _status;
    final base = switch (phase) {
      CameraPhase.failed => CameraProblem(
        failure: failure,
        onClose: _close,
        extra: [
          PencilButton(
            key: const ValueKey('scan-gallery'),
            index: 1,
            primary: false,
            onPressed: busy ? null : _pickFromGallery,
            label: Strings.scanGallery,
          ),
        ],
      ),
      CameraPhase.opening => const CameraOpening(),
      _ => _Viewfinder(
        gateway: _camera,
        busy: busy,
        status: status,
        strip: busy ? const [] : _strip,
        locked: _pill == ScanPill.looking || _pill == ScanPill.done,
        fake: widget.matcher is FakeMugMatcher,
        onSize: (size) => _view = size,
        onShoot: _shoot,
        onGallery: busy ? null : _pickFromGallery,
        onStrip: _pickFromStrip,
        onScanAgain: _scanAgain,
        onMore: _more,
        onSearch: _openSearch,
      ),
    };
    // The readout covers the view: on only when asked for with
    // `--dart-define=MUKI_DIAG_OVERLAY=true`. MUKI_DIAGNOSTICS alone only
    // logs, so a test build can be read from logcat with a clean camera.
    final diagnosticsReadout = const bool.fromEnvironment('MUKI_DIAG_OVERLAY')
        ? widget.services.diagnostics
        : null;
    final undoable = _undoable;
    final undoMug = undoable == null ? null : _mug(undoable.mugId);
    final confirm = _confirm;
    // The back gesture does what the close button does: it waits for the
    // photo bake of the last add, so the mug keeps its own picture.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: colors.inkFixed,
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              base,
              // Only in a phone test build; below the buttons and the undo chip.
              if (diagnosticsReadout != null)
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: AppSizes.tap + AppSpacing.m + 80,
                    ),
                    child: FractionallySizedBox(
                      widthFactor: 0.6,
                      child: DiagnosticsPanel(diagnostics: diagnosticsReadout),
                    ),
                  ),
                ),
              // Without the live view (the camera is off or opening) the status
              // still shows, so the gallery path has feedback.
              if (status != null &&
                  (phase == CameraPhase.opening || phase == CameraPhase.failed))
                _StatusPill(text: status.$1, working: status.$2 && !_asking),
              if (_choices case final List<Mug> mugs)
                _ChoiceSheet(mugs: mugs, onPick: _choose, onNone: _noneOfThese),
              if (_searching)
                _SearchSheet(onPick: _pickFromSearch, onClose: _closeSearch),
              if (confirm != null)
                _ConfirmCard(
                  data: confirm,
                  onYes: _confirmYes,
                  onNo: _confirmNo,
                  onOwn: _confirmOwn,
                ),
              _TopBar(
                count: _added.length,
                onClose: _close,
                onDone: busy ? null : _done,
              ),
              if (undoable != null && undoMug != null)
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: AppSizes.tap + AppSpacing.m,
                      left: AppSpacing.m,
                      right: AppSpacing.m,
                    ),
                    child: _UndoChip(
                      mug: undoMug,
                      copy: undoable.copy,
                      onUndo: _undo,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The close button, the running count and Done.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.count,
    required this.onClose,
    required this.onDone,
  });

  final int count;
  final VoidCallback onClose;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s),
        child: Row(
          spacing: AppSpacing.s,
          children: [
            CameraCloseButton(onClose: onClose),
            Expanded(
              child: count == 0
                  ? const SizedBox.shrink()
                  : Center(
                      heightFactor: 1,
                      child: Semantics(
                        liveRegion: true,
                        child: PencilTag(
                          key: const ValueKey('scan-count'),
                          label: Strings.scanCount(count),
                          hanging: false,
                        ),
                      ),
                    ),
            ),
            PencilButton(
              key: const ValueKey('scan-done'),
              onPressed: onDone,
              label: Strings.scanDone,
            ),
          ],
        ),
      ),
    );
  }
}

/// The preview with the outline, the status pill, the strip of likely mugs and
/// the controls: a small gallery button, a small shutter, the fake badge.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({
    required this.gateway,
    required this.busy,
    required this.status,
    required this.strip,
    required this.locked,
    required this.fake,
    required this.onSize,
    required this.onShoot,
    required this.onGallery,
    required this.onStrip,
    required this.onScanAgain,
    required this.onMore,
    required this.onSearch,
  });

  final CameraGateway gateway;
  final bool busy;

  /// The pill's text and whether it is the "working" one, or null for none.
  final (String, bool)? status;

  /// The likely mugs to tap, best first, or none.
  final List<Mug> strip;

  /// True while a mug is in the outline and being dealt with: the outline
  /// takes the lamp colour.
  final bool locked;

  /// A fake matcher is on (a debug build): say so on screen.
  final bool fake;

  /// Told the size of the view, which the live loop maps the outline with.
  final ValueChanged<Size> onSize;
  final VoidCallback onShoot;
  final VoidCallback? onGallery;
  final ValueChanged<Mug> onStrip;
  final VoidCallback onScanAgain;
  final VoidCallback onMore;
  final VoidCallback onSearch;

  /// The small shutter: a fallback, not the main way in.
  static const double _shutter = 48;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreviewFill(gateway: gateway),
        LayoutBuilder(
          builder: (context, box) {
            final size = Size(box.maxWidth, box.maxHeight);
            onSize(size);
            final rect = OutlineGeometry.outlineRect(size);
            return Stack(
              children: [
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: MugOutline(
                      width: rect.width,
                      color: locked ? colors.lamp : null,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.l),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.s,
              children: [
                if (status case (final String text, final bool working))
                  _Pill(text: text, working: working),
                if (strip.isNotEmpty)
                  _Strip(
                    mugs: strip,
                    onPick: onStrip,
                    onMore: onMore,
                    onSearch: onSearch,
                    onAgain: onScanAgain,
                  ),
                SizedBox(
                  height: _shutter,
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: AppSpacing.s),
                            child: PencilButton(
                              key: const ValueKey('scan-gallery'),
                              index: 1,
                              primary: false,
                              onPressed: onGallery,
                              label: Strings.scanGallery,
                            ),
                          ),
                        ),
                      ),
                      CaptureShutter(
                        enabled: !busy,
                        onPressed: onShoot,
                        size: _shutter,
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: fake
                              ? const Padding(
                                  padding: EdgeInsets.only(right: AppSpacing.s),
                                  // Developer text, English only: a debug
                                  // build with a fake matcher adds random mugs.
                                  child: PencilTag(
                                    key: ValueKey('scan-fake-badge'),
                                    label: 'FAKE MATCHER',
                                    hanging: false,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The status line of the live view: a hint ("Fit a mug in the outline"),
/// "Hold still", "Looking...", or why the last photo added nothing.
class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.working});

  final String text;
  final bool working;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: PencilCard(
        key: ValueKey(
          working
              ? 'scan-working'
              : text == Strings.scanHint
              ? 'scan-hint'
              : 'scan-notice',
        ),
        carriesText: false,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.m,
          vertical: AppSpacing.s,
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }
}

/// The live strip: the three likeliest mugs as catalog pictures with their
/// names, to tap, "More", "Scan again" and "Search". Frozen: the loop does not look
/// while it shows.
class _Strip extends StatelessWidget {
  const _Strip({
    required this.mugs,
    required this.onPick,
    required this.onMore,
    required this.onSearch,
    required this.onAgain,
  });

  final List<Mug> mugs;
  final ValueChanged<Mug> onPick;
  final VoidCallback onMore;
  final VoidCallback onSearch;
  final VoidCallback onAgain;

  static const double _picture = 56;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s),
      child: PencilCard(
        key: const ValueKey('scan-strip'),
        carriesText: false,
        padding: const EdgeInsets.all(AppSpacing.s),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.xs,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(Strings.scanMaybe, style: text.labelLarge),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.s,
              children: [
                for (final mug in mugs)
                  Flexible(
                    child: PencilCard(
                      key: ValueKey('scan-strip-${mug.id}'),
                      onTap: () => onPick(mug),
                      semanticLabel: mug.localName,
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      child: SizedBox(
                        width: _picture + AppSpacing.m,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CatalogMugImage(mug: mug, size: _picture),
                            Text(
                              mug.localName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: text.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.xs,
              children: [
                PencilButton(
                  key: const ValueKey('scan-more'),
                  primary: false,
                  onPressed: onMore,
                  label: Strings.scanMore,
                ),
                PencilButton(
                  key: const ValueKey('scan-again'),
                  primary: false,
                  onPressed: onAgain,
                  label: Strings.scanAgain,
                ),
                PencilButton(
                  key: const ValueKey('scan-search'),
                  primary: false,
                  onPressed: onSearch,
                  label: Strings.scanSearch,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Is this the right mug?": the user's own cut-out on one side and the
/// catalog picture on the other, the name, year and series, "Yes, add" and
/// "No". A dimmed screen behind; nothing happens until one is tapped.
class _ConfirmCard extends StatelessWidget {
  const _ConfirmCard({
    required this.data,
    required this.onYes,
    required this.onNo,
    required this.onOwn,
  });

  final _Confirm data;
  final VoidCallback onYes;
  final VoidCallback onNo;

  /// "Add with my photo": the optional extra; "Yes, add" uses the catalog
  /// picture.
  final VoidCallback onOwn;

  static const double _picture = 132;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final mug = data.mug;
    final meta = Strings.mugMeta(mug.year, mug.localSeries);
    Widget side(String label, Widget picture) => Column(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        SizedBox(width: _picture, height: _picture, child: picture),
        Text(label, style: text.labelMedium),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: colors.inkFixed.withValues(alpha: 0.6)),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s),
            child: PencilCard(
              key: const ValueKey('scan-confirm'),
              carriesText: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.s,
                children: [
                  // Read out when the card opens: the question with the name,
                  // so a screen reader user hears which mug it is about.
                  Semantics(
                    key: const ValueKey('scan-confirm-question'),
                    header: true,
                    liveRegion: true,
                    label: Strings.scanConfirmSpoken(mug.localName),
                    child: ExcludeSemantics(
                      child: Text(
                        Strings.scanConfirmTitle,
                        textAlign: TextAlign.center,
                        style: text.titleMedium,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      side(
                        Strings.scanConfirmYours,
                        _CutoutView(
                          key: const ValueKey('scan-confirm-yours'),
                          image: data.cutout,
                          png: data.png,
                        ),
                      ),
                      side(
                        Strings.scanConfirmCatalog,
                        CatalogMugImage(
                          key: const ValueKey('scan-confirm-catalog'),
                          mug: mug,
                          size: _picture,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    mug.localName,
                    textAlign: TextAlign.center,
                    style: text.titleSmall,
                  ),
                  if (meta != null)
                    Text(
                      meta,
                      textAlign: TextAlign.center,
                      style: text.bodySmall,
                    ),
                  SuggestedPrice(
                    key: const ValueKey('scan-confirm-price'),
                    mug: mug,
                    textAlign: TextAlign.center,
                    style: text.bodyMedium,
                  ),
                  Row(
                    spacing: AppSpacing.s,
                    children: [
                      Expanded(
                        child: PencilButton(
                          key: const ValueKey('scan-confirm-no'),
                          index: 1,
                          primary: false,
                          onPressed: onNo,
                          label: Strings.scanConfirmNo,
                        ),
                      ),
                      Expanded(
                        child: PencilButton(
                          key: const ValueKey('scan-confirm-yes'),
                          onPressed: onYes,
                          label: Strings.scanConfirmYes,
                        ),
                      ),
                    ],
                  ),
                  PencilButton(
                    key: const ValueKey('scan-confirm-own'),
                    index: 2,
                    primary: false,
                    onPressed: onOwn,
                    label: Strings.scanConfirmOwn,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A cut-out picture from plain pixels, drawn fitted in its box. It turns the
/// pixels into an engine image once, off the UI thread.
class _CutoutView extends StatefulWidget {
  const _CutoutView({super.key, this.image, this.png})
    : assert(image != null || png != null);

  /// Plain pixels, or a finished PNG.
  final RgbaImage? image;
  final Uint8List? png;

  @override
  State<_CutoutView> createState() => _CutoutViewState();
}

class _CutoutViewState extends State<_CutoutView> {
  ui.Image? _image;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    final src = widget.image;
    if (src == null) return;
    unawaited(_load(src));
  }

  /// The engine reads the pixels premultiplied. Up to 640x640 pixels: done
  /// in slices between frames, not in one block in initState.
  Future<void> _load(RgbaImage src) async {
    final px = Uint8List.fromList(src.pixels);
    // About 1 ms of work per frame; 640x640 takes 4 frames.
    const slice = 4 * 131072;
    for (var start = 0; start < px.length; start += slice) {
      if (_gone) return;
      final end = start + slice < px.length ? start + slice : px.length;
      for (var i = start; i < end; i += 4) {
        final a = px[i + 3];
        if (a == 255) continue;
        px[i] = px[i] * a ~/ 255;
        px[i + 1] = px[i + 1] * a ~/ 255;
        px[i + 2] = px[i + 2] * a ~/ 255;
      }
      if (end < px.length) await SchedulerBinding.instance.endOfFrame;
    }
    if (_gone) return;
    ui.decodeImageFromPixels(
      px,
      src.width,
      src.height,
      ui.PixelFormat.rgba8888,
      (image) {
        if (_gone) {
          image.dispose();
        } else {
          setState(() => _image = image);
        }
      },
    );
  }

  @override
  void dispose() {
    _gone = true;
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final png = widget.png;
    if (png != null) return Image.memory(png, fit: BoxFit.contain);
    final image = _image;
    return image == null
        ? const SizedBox.shrink()
        : RawImage(image: image, fit: BoxFit.contain);
  }
}

/// What the scan is doing ("looking for your mug") or why it added nothing, on
/// a card above the buttons. Drawn over the camera view and over the problem
/// view alike, so the gallery path always has feedback.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.text, required this.working});

  final String text;
  final bool working;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.m,
          right: AppSpacing.m,
          bottom: AppSizes.shutter + AppSpacing.l * 2,
        ),
        child: Semantics(
          liveRegion: true,
          child: PencilCard(
            key: working
                ? const ValueKey('scan-working')
                : const ValueKey('scan-notice'),
            carriesText: false,
            tint: working ? null : PencilTint.heart,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.m,
              vertical: AppSpacing.s,
            ),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
      ),
    );
  }
}

/// "Added X" with a small picture and the Undo tab. It stays a few seconds
/// ([MotionSpecs.noteHoldUndo]); the screen drops it, no animation.
class _UndoChip extends StatelessWidget {
  const _UndoChip({
    required this.mug,
    required this.copy,
    required this.onUndo,
  });

  final Mug mug;
  final bool copy;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final message = copy
        ? Strings.scanCopyAdded(mug.localName)
        : Strings.scanAdded(mug.localName);
    return Semantics(
      liveRegion: true,
      container: true,
      label: message,
      child: PencilCard(
        key: const ValueKey('scan-undo-chip'),
        tint: PencilTint.lamp,
        carriesText: false,
        padding: const EdgeInsets.all(AppSpacing.s),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.s,
          children: [
            ExcludeSemantics(child: MugPicture(mug: mug, size: 48)),
            Flexible(
              child: ExcludeSemantics(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ),
            PencilButton(
              key: const ValueKey('scan-undo'),
              pullTab: true,
              label: Strings.undo,
              onPressed: onUndo,
            ),
          ],
        ),
      ),
    );
  }
}

/// The list of likely mugs: a dimmed screen with a card at the bottom, one
/// row per mug (the catalog cut-out, the name, the year) and "None of these".
class _ChoiceSheet extends StatelessWidget {
  const _ChoiceSheet({
    required this.mugs,
    required this.onPick,
    required this.onNone,
  });

  final List<Mug> mugs;
  final ValueChanged<Mug> onPick;
  final VoidCallback onNone;

  static const double _picture = 64;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          key: const ValueKey('scan-scrim'),
          behavior: HitTestBehavior.opaque,
          // A touch shortcut for "None of these"; that button is the way
          // for a screen reader.
          excludeFromSemantics: true,
          onTap: onNone,
          child: ColoredBox(color: colors.inkFixed.withValues(alpha: 0.6)),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height * 0.8),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.s),
              child: PencilCard(
                key: const ValueKey('scan-sheet'),
                carriesText: false,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.s,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          Strings.scanWhich,
                          textAlign: TextAlign.center,
                          style: text.titleMedium,
                        ),
                      ),
                      for (var i = 0; i < mugs.length; i++)
                        PencilCard(
                          key: ValueKey('scan-choice-${mugs[i].id}'),
                          index: i,
                          onTap: () => onPick(mugs[i]),
                          semanticLabel: mugs[i].localName,
                          padding: const EdgeInsets.all(AppSpacing.s),
                          child: Row(
                            spacing: AppSpacing.m,
                            children: [
                              CatalogMugImage(mug: mugs[i], size: _picture),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      mugs[i].localName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyLarge,
                                    ),
                                    if (Strings.mugMeta(
                                          mugs[i].year,
                                          mugs[i].localSeries,
                                        )
                                        case final String meta)
                                      Text(meta, style: text.bodySmall),
                                    SuggestedPrice(
                                      key: ValueKey('scan-price-${mugs[i].id}'),
                                      mug: mugs[i],
                                      style: text.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      PencilButton(
                        key: const ValueKey('scan-none'),
                        index: 1,
                        primary: false,
                        onPressed: onNone,
                        label: Strings.scanNone,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The search of the whole catalog by name, from the strip: a dimmed screen
/// with a card at the bottom, the search field, the matching mugs (built
/// lazily) and "Back".
class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.onPick, required this.onClose});

  final ValueChanged<Mug> onPick;
  final VoidCallback onClose;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  String _query = '';

  static const double _picture = 48;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height;
    final lower = _query.trim().toLowerCase();
    final all = CatalogScope.of(context).catalog?.mugs ?? const <Mug>[];
    final shown = lower.isEmpty
        ? all
        : [
            for (final m in all)
              if (m.nameContains(lower)) m,
          ];
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          // A touch shortcut for "Back"; that button is the way for a screen
          // reader.
          excludeFromSemantics: true,
          onTap: widget.onClose,
          child: ColoredBox(color: colors.inkFixed.withValues(alpha: 0.6)),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.s),
            child: PencilCard(
              key: const ValueKey('scan-search-sheet'),
              carriesText: false,
              child: SizedBox(
                height: height * 0.7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.s,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        Strings.scanSearchTitle,
                        textAlign: TextAlign.center,
                        style: text.titleMedium,
                      ),
                    ),
                    PencilTextField(
                      key: const ValueKey('scan-search-field'),
                      hint: Strings.searchHint,
                      textInputAction: TextInputAction.search,
                      onChanged: (q) => setState(() => _query = q),
                    ),
                    Expanded(
                      child: shown.isEmpty
                          ? Center(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  Strings.scanSearchEmpty,
                                  style: text.bodyMedium,
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: shown.length,
                              itemBuilder: (context, i) {
                                final mug = shown[i];
                                return Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.xs,
                                  ),
                                  child: PencilCard(
                                    key: ValueKey('scan-search-${mug.id}'),
                                    onTap: () => widget.onPick(mug),
                                    semanticLabel: mug.localName,
                                    padding: const EdgeInsets.all(
                                      AppSpacing.xs,
                                    ),
                                    child: Row(
                                      spacing: AppSpacing.s,
                                      children: [
                                        CatalogMugImage(
                                          mug: mug,
                                          size: _picture,
                                        ),
                                        Expanded(
                                          child: Text(
                                            mug.localName,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.bodyLarge,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    PencilButton(
                      key: const ValueKey('scan-search-back'),
                      primary: false,
                      onPressed: widget.onClose,
                      label: Strings.back,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
