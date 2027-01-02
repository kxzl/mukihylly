import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../data/camera_gateway.dart';
import '../../data/capture_diagnostics.dart';
import '../../data/cutout_note.dart';
import '../../data/fake_mug_matcher.dart';
import '../../data/frame_analyzer.dart';
import '../../data/matcher_host.dart';
import '../../data/photo_picker.dart';
import '../../data/photo_pipeline.dart';
import '../../data/scan_adder.dart';
import '../../logic/camera_frame.dart';
import '../../logic/frame_gate.dart';
import '../../logic/mug_matcher.dart';
import '../../logic/outline_region.dart';
import '../../logic/rgba_image.dart';
import '../../logic/scan_decider.dart';
import '../../logic/subject_segmenter.dart';
import '../../models/catalog.dart';
import '../../models/mug.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../capture_scope.dart';
import '../catalog_images_scope.dart';
import '../catalog_scope.dart';
import '../collection_scope.dart';
import '../motion/motion_specs.dart';
import '../motion/page_turn.dart';
import '../icons/pencil_icons.dart';
import '../pencil/pencil.dart';
import '../recognition_scope.dart';
import '../widgets/camera_parts.dart';
import '../widgets/camera_session.dart';
import '../widgets/catalog_mug_image.dart';
import '../widgets/diagnostics_panel.dart';
import '../widgets/mug_outline.dart';
import '../routes.dart';
import '../ui_scale.dart';
import '../widgets/mug_picture.dart';
import 'scan_lists.dart';
import 'scan_summary_screen.dart';
import 'settings/printed_panel.dart';
import '../widgets/toggle_mark.dart';
import '../widgets/whole_name.dart';

part 'scan_widgets.dart';

/// Quick scan: the camera looks at the outline all the time, like a code
/// scanner. Fit one mug in the outline; the app cuts it out, looks it up in
/// the catalog and shows a strip of the three likeliest mugs, best first: at
/// once when it is sure, else after two looks. One tap adds that mug (with its
/// name, year, series and value from the catalog) with the catalog picture and
/// shows an Undo chip. "More" lists the top five, where the user's own picture
/// can be kept instead; "Search" looks in the whole catalog. It never adds
/// without a tap.
///
/// After a mug was dealt with, the same mug is not offered again until the
/// outline has been empty (or shown another mug) for a moment; coming back
/// after that, picking it asks "add another copy?" if it is already owned. The
/// loop stops while a strip, sheet or question is open, while the app is in the
/// background and when the screen closes. The gallery button and a small
/// shutter stay as a second way in: one photo, the same checks, and the list
/// of likely mugs.
///
/// A phone without the cut-out (no Google Play services, or it does not come
/// in time) scans all the same, on the square under the outline: less exact,
/// with the box crop's own rules, and with "Find by name" always there. The
/// cut-out takes over as soon as it arrives.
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
    this.fromFind = false,
  });

  /// The camera was asked for on the Find page, so "Find by name" on the
  /// camera-off page goes back there instead of opening a second one.
  final bool fromFind;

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
  static Route<void>? route(BuildContext context, {bool? fromFind}) {
    final services = CaptureScope.of(context);
    final matcher = RecognitionScope.maybeOf(context);
    if (services == null || matcher == null) return null;
    return PageTurnRoute<void>(
      settings: const RouteSettings(name: '/scan'),
      builder: (_) => ScanScreen(
        services: services,
        matcher: matcher,
        fromFind:
            fromFind ?? ModalRoute.of(context)?.settings.name == AppRoutes.find,
      ),
    );
  }

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

/// The open list of likely mugs, and what it was made from.
class _Choices {
  const _Choices(
    this.mugs,
    this.result, {
    this.cutout,
    this.png,
    this.live,
    this.sure,
    this.gallery = false,
    this.square = false,
    this.offerOwn = true,
  });

  final List<Mug> mugs;
  final MatchResult result;

  /// The cut-out of the live look, or the finished picture of a shutter or
  /// gallery photo: kept as the mug's photo only with "Add with my own photo".
  final RgbaImage? cutout;
  final Uint8List? png;

  /// The live look the list came from: its photo is cut again from the whole
  /// frame.
  final FrameMatched? live;

  /// The mug the app was sure of, when it was sure.
  final String? sure;

  /// A gallery photo: says nothing about the mug in the outline.
  final bool gallery;

  /// Looked at without the cut-out: the own photo is kept as it is, a square.
  final bool square;

  /// False for the list after Undo: its camera frame is gone, so the user's
  /// own photo could only be a small one.
  final bool offerOwn;

  /// The match vector a pick teaches: a live look's only (a shutter or gallery
  /// picture is not what the live scan sees).
  Float32List? get vector => cutout != null ? result.vector : null;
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

  @override
  bool get galleryOpen => _picking && !fetchingPhoto.value;

  void _fetchChanged() => setState(() {});

  /// True while the app finishes the bakes of this session's photos.
  bool _finishing = false;

  /// True once the screen is on its way out (close, back or Done).
  bool _leaving = false;

  /// True while a scan, a shot, the picker, the question, the list or the search
  /// holds the screen: the shutter, Gallery and Done wait, and the live loop
  /// stops.
  bool get _busy =>
      _working ||
      _shooting ||
      _picking ||
      _asking ||
      _finishing ||
      _choices != null ||
      _searching;

  /// Why the last scan added nothing, or null. It stays [noticeHold], or
  /// until a list or a strip takes over; the camera's frames do not
  /// take it away.
  String? _notice;

  /// `Mug.nameJoints` of the mug that [_notice] names, if it names one.
  List<String>? _noticeJoints;
  Timer? _noticeTimer;

  /// Why the live view does not look at frames, or null. Shown when there is
  /// no [_notice], until a look works.
  String? _offReason;

  /// How long a message stays: time to notice it and read two lines.
  static const Duration noticeHold = Duration(seconds: 8);

  /// The open list of likely mugs, or null.
  _Choices? _choices;

  /// True while the search of the catalog is open, and the live look it was
  /// opened from: a pick there teaches the phone that mug.
  bool _searching = false;
  MatchResult? _searchLook;
  String? _searchSure;

  /// True while the "another copy?" question is on screen.
  bool _asking = false;

  /// What this session added, oldest first.
  final List<ScanAdded> _added = [];

  /// The add the Undo chip is for, and its timer.
  ScanAdded? _undoable;
  Timer? _undoTimer;

  /// The live look [_undoable] came from, for the list after Undo; null when it
  /// did not come from a live look. Only the newest add's, without its camera
  /// frame (about 4 MB), and only while the chip shows. [sure] is the mug the
  /// app was sure of, [square] whether the look was made without the cut-out.
  ({MatchResult result, RgbaImage cutout, String? sure, bool square})?
  _undoLook;

  /// Adds that were undone: their photo is never attached.
  final Set<ScanAdded> _undone = {};

  /// The photo bakes that run now.
  final Set<Future<void>> _bakes = {};

  /// Set when an own photo was lost, so leaving can stop to let it be read.
  bool _photoLost = false;

  int _seq = 0;

  Catalog? _catalogOf;
  Map<String, Mug> _byId = const {};

  // ---- the live loop

  final FrameGate _gate = FrameGate();
  final ScanDecider _decider = ScanDecider(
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

  /// The sure rule for a shutter or gallery photo: the live loop's, with the
  /// own-reference bar of a cut-out (a photo is always cut out).
  static final ScanDecider _photoRule = ScanDecider(
    personalAskScore: ScanDecider.personalAskScoreCutout,
    personalAskMargin: ScanDecider.personalAskMarginCutout,
  );

  /// The same for a photo looked at without the cut-out ([_square]).
  static final ScanDecider _squareRule = ScanDecider();

  /// When the mug now in the outline was first looked at (wall clock), for
  /// the "first strip at" diagnostic. Cleared by an empty outline and by an
  /// answer (a strip, an add); a look at the mug that was just dealt
  /// with does not start it, so each mug has its own time.
  DateTime? _seenAt;

  /// The size of the view the outline is drawn in, from the last layout.
  Size? _view;

  /// Where the outline lies in [_view]: the looks are cut out there.
  Rect? _outline;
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

  /// True while Google Play fetches what cuts the mug out: the screen says so,
  /// asks every [moduleCheckEvery] and goes on by itself.
  bool _gettingReady = false;
  Timer? _moduleTimer;

  static const Duration moduleCheckEvery = Duration(seconds: 3);

  /// One check at a time: one that hangs is not joined by more.
  bool _checking = false;

  /// True while this phone has no cut-out to use: the looks are the square
  /// under the outline ([FrameAnalyzer.withoutCutout]). The cut-out is still
  /// asked for, and takes over when it is there.
  bool _square = false;

  /// A look on this page has cut a mug out.
  bool _cutWorked = false;

  /// Runs from the start until the phone says whether it has the cut-out. When
  /// it ends first (a slow or stuck download, or a phone that only looks as if
  /// it had Google Play), the camera goes on without.
  Timer? _patience;
  bool _patienceHeld = false;
  static const Duration cutoutPatience = Duration(seconds: 30);

  /// The same on a phone where that has happened before ([CutoutNote]).
  static const Duration shortPatience = Duration(seconds: 3);

  /// How often a phone that says it has no cut-out is asked again: the error
  /// of a phone with Google Play may pass.
  static const Duration unavailableCheckEvery = Duration(seconds: 15);

  late final CutoutNote _note = CutoutNote(widget.services.photos.documents);
  bool _noted = false;

  String get _waitText =>
      _held != null ? Strings.scanPhotoWaits : Strings.scanGettingReady;

  /// A gallery photo picked while the camera was getting ready: it is looked
  /// at when it is.
  File? _held;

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

  /// True when the last look without the cut-out saw nothing like a mug. (With
  /// the cut-out, its mask says so.)
  bool _noMug = false;

  /// Counts pauses of the loop: an analysis that ends after a pause is dropped.
  int _epoch = 0;
  ScanPill _pill = ScanPill.fit;
  List<Mug> _strip = const [];

  /// The own reference kept for an add ([LearningMatcher.learn]), so an Undo
  /// drops it again.
  final Expando<(String, Float32List)> _learned = Expando('learned');

  /// The own reference an add dropped as wrong ([LearningMatcher.forget]), so
  /// an Undo keeps it again.
  final Expando<(String, Future<Float32List?>)> _dropped = Expando('dropped');

  /// How many changes of the own references are being saved. No frame is looked
  /// at meanwhile: it would be matched against the old ones.
  int _saving = 0;

  /// False once a check says this phone will never get the cut-out (no Google
  /// Play services).
  bool _cutoutMayCome = true;

  /// The looks without the cut-out on a phone that may still get it: they are
  /// not kept as own references, the bars were fitted on cut-out looks.
  final Expando<bool> _unfit = Expando('unfit look');

  /// The match the frozen strip shows.
  MatchResult? _stripResult;

  /// The mug the app was sure of when the strip came, or null, and whether its
  /// look was made without the cut-out (which may have come since).
  String? _stripSure;
  bool _stripSquare = false;
  FrameMatched? _lastMatched;

  /// The full-resolution cut for an own photo, keyed by the live cut-out it
  /// stands in for: the photo that is kept is baked from it when it is ready
  /// and usable ([FrameAnalyzer.cutPhoto]), else from the live cut-out.
  final Expando<Future<RgbaImage?>> _sharper = Expando('sharper cut');

  /// When the gate values were last written to the readout: at most twice a
  /// second, so the log stays readable.
  int _gateLoggedAt = -1000000;

  /// True when the loop should be reading frames now.
  bool get _wantStream =>
      mounted &&
      phase == CameraPhase.ready &&
      !_busy &&
      _saving == 0 &&
      !_unavailable;

  late final Object _visit;

  @override
  void initState() {
    super.initState();
    _visit = widget.services.pipeline.enter();
    fetchingPhoto.addListener(_fetchChanged);
    initCamera();
    // The segmenter and the matcher warm up while the user frames the first
    // mug (the first match on the phone took 600 ms, later ones 270).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_warmSegmenter());
      unawaited(_warmMatcher());
    });
  }

  /// Warms the segmenter up, and says at once when it is not there yet: a
  /// look, which would find out too, needs a mug held still first.
  Future<void> _warmSegmenter() async {
    final segmenter = widget.services.pipeline.segmenter;
    if (segmenter is CheckableSegmenter) {
      _startPatience();
      unawaited(_readNote());
    }
    await segmenter.warmUp();
    if (mounted && segmenter is CheckableSegmenter) await _checkModule();
  }

  void _startPatience() {
    _patience?.cancel();
    _patience = Timer(_noted ? shortPatience : cutoutPatience, () {
      unawaited(_note.set());
      _noted = true;
      _goWithoutCutout();
    });
  }

  void _endPatience() {
    _patience?.cancel();
    _patienceHeld = false;
  }

  Future<void> _readNote() async {
    if (!await _note.isSet() || !mounted) return;
    _noted = true;
    if (_patience?.isActive ?? false) _startPatience();
  }

  /// The looks, the shutter and the gallery go on without the cut-out.
  void _goWithoutCutout() {
    _endPatience();
    if (!mounted || _square) return;
    diagnostics?.event('no cut-out: looking at the square');
    _square = true;
    _gettingReady = false;
    _changeLooks();
    _retries = 0;
    _offReason = null;
    _lookAgain();
    // One look or photo may have said so, on a phone that has it.
    if (widget.services.pipeline.segmenter is CheckableSegmenter &&
        !(_moduleTimer?.isActive ?? false)) {
      _armModuleTimer(unavailableCheckEvery);
    }
    _lookAtHeld();
  }

  /// The cut-out is there after all.
  void _cutoutArrived() {
    diagnostics?.event('the cut-out is there');
    _square = false;
    _changeLooks();
    _update(() {});
  }

  void _changeLooks() {
    _analyzer.withoutCutout = _square;
    _noMug = false;
    _decider.looksAre(cutout: kLiveSegmentation && !_square);
    // Looks of the other kind still under way are dropped; likely mugs on
    // screen stay.
    _epoch++;
    if (_strip.isEmpty) _decider.pause();
  }

  /// Looks at the gallery photo that waited, unless something is open.
  void _lookAtHeld() {
    final held = _held;
    if (held != null && !_busy) unawaited(_scan(held, ownsFile: false));
  }

  void _waitForModule() {
    if (!(_patience?.isActive ?? false)) _startPatience();
    _noticeTimer?.cancel();
    _retryTimer?.cancel();
    _update(() {
      _gettingReady = true;
      _unavailable = true;
      _notice = null;
      _offReason = _waitText;
    });
    _armModuleTimer();
  }

  void _armModuleTimer([Duration every = moduleCheckEvery]) {
    _moduleTimer?.cancel();
    // Nothing is asked in the background: the return to the app asks.
    final app = WidgetsBinding.instance.lifecycleState;
    if (app != null && app != AppLifecycleState.resumed) return;
    _moduleTimer = Timer(every, _checkModule);
  }

  Future<void> _checkModule() async {
    _moduleTimer?.cancel();
    final segmenter = widget.services.pipeline.segmenter;
    if (_checking) return;
    _checking = true;
    // One that cannot be asked is simply tried again.
    final state = segmenter is CheckableSegmenter
        ? await segmenter.checkInTime()
        : SegmenterState.ready;
    _checking = false;
    if (!mounted) return;
    _cutoutMayCome = state != SegmenterState.unavailable;
    switch (state) {
      case SegmenterState.downloading:
        if (_square) {
          _lookAtHeld();
          _armModuleTimer();
        } else if (!_gettingReady && _cutWorked) {
          // A check given up on a phone that cuts: the camera stays on.
          _armModuleTimer();
        } else if (!_gettingReady) {
          _waitForModule();
        } else {
          if (_offReason != _waitText) setState(() => _offReason = _waitText);
          _armModuleTimer();
        }
      case SegmenterState.ready:
        _endPatience();
        if (_noted) unawaited(_note.clear());
        _noted = false;
        // The picker or the search is open: the photo waits for it.
        if (_held != null && _busy) return _armModuleTimer();
        if (_square) _cutoutArrived();
        if (_gettingReady) {
          _gettingReady = false;
          _retries = 0;
          setState(() => _offReason = null);
          _lookAgain();
        }
        _lookAtHeld();
      case SegmenterState.unavailable:
        _goWithoutCutout();
        _lookAtHeld();
        _armModuleTimer(unavailableCheckEvery);
    }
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
    _moduleTimer?.cancel();
    _patience?.cancel();
    if (_held case final held?) _discard(held);
    fetchingPhoto.removeListener(_fetchChanged);
    widget.services.pipeline.leave(_visit);
    unawaited(_analyzer.dispose());
    disposeCamera();
    super.dispose();
  }

  @override
  void cameraPhaseChanged() {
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
    if (state != AppLifecycleState.resumed) {
      _moduleTimer?.cancel();
      // Only time on this page counts.
      if (_patience?.isActive ?? false) {
        _patience!.cancel();
        _patienceHeld = true;
      }
    } else if (_patienceHeld) {
      _patienceHeld = false;
      _startPatience();
    }
    if (state == AppLifecycleState.resumed &&
        (_gettingReady ||
            _square &&
                widget.services.pipeline.segmenter is CheckableSegmenter)) {
      unawaited(_checkModule());
    }
    if (state == AppLifecycleState.resumed && !_gettingReady && _unavailable) {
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
    final region = OutlineGeometry.outlineRegion(
      view,
      _camera.previewAspect,
      outline: _outline,
    );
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
    // A pause, a list or a close came meanwhile: this look is stale.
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
        // Cut-outs work, whatever the check still waits for.
        if (!_square && _hasAlpha(outcome.cutout)) {
          _cutWorked = true;
          _endPatience();
        }
        _lastMatched = outcome;
        final top = outcome.result.top;
        diagnostics?.event(
          'live: ${top.isEmpty ? 'none' : '${top.first.mugId} '
                    '${top.first.score.toStringAsFixed(3)}'}'
          '${top.length > 1 ? ' / ${top[1].score.toStringAsFixed(3)}' : ''} '
          'auto ${outcome.result.autoAdd} ${outcome.result.why ?? ''}',
        );
        final vector = outcome.result.vector;
        if (_square &&
            _cutoutMayCome &&
            widget.services.pipeline.segmenter is CheckableSegmenter &&
            vector != null) {
          _unfit[vector] = true;
        }
        final decision = _decider.matched(frame.atMs, outcome.result);
        _noMug =
            _square &&
            (top.isEmpty || top.first.score < ScanDecider.stripScoreBox);
        final last = decision.pill == ScanPill.done && decision.sureId == null;
        _seenAt = last ? null : _seenAt ?? started;
        _apply(decision, outcome);
      case FrameUnavailable(:final downloading):
        if (_square) {
          _stopLooking(Strings.scanLiveBroken);
        } else {
          downloading ? _waitForModule() : _goWithoutCutout();
        }
      case FrameFailed(:final why):
        diagnostics?.event('live frame failed: $why');
        if (++_failedLooks >= maxFailedLooks) {
          // Cuts that hang, and the phone has not said that it can cut.
          _patience?.isActive ?? false
              ? _goWithoutCutout()
              : _stopLooking(Strings.scanLiveBroken);
        }
    }
    // Nothing new in the outline (empty, or the mug just dealt with): look
    // less often until it changes.
    final pill = _decider.pill;
    // A smeared picture of a still scene (on the phone: an empty table,
    // sharpness 0.04, looked at five times a second) waits for a change too.
    // One look that misses the mug just dealt with is no proof that it left:
    // keep looking until it is seen again or has been away long enough.
    _quiet =
        outcome is FrameBlurry ||
        ((outcome is FrameEmpty && !_decider.leaving ||
                outcome is FrameMatched) &&
            (pill == ScanPill.fit || pill == ScanPill.done || _noMug));
    if (_quiet) _gate.mark();
  }

  /// Shows what [decision] says.
  void _apply(ScanDecision decision, [FrameMatched? matched]) {
    final sure = decision.sureId;
    if (sure != null && _mug(sure) == null) {
      // The matcher knows a mug the loaded catalog does not: skip it (it is
      // blocked, so it is not offered again until it has been away).
      diagnostics?.event('matched mug $sure is not in the catalog');
      _decider
        ..refuse(sure)
        ..pause();
      setState(() => _pill = ScanPill.fit);
      return;
    }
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
        _stripSure = sure;
        _stripSquare = _square;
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

  static bool _hasAlpha(RgbaImage image) {
    final px = image.pixels;
    for (var i = 3; i < px.length; i += 4) {
      if (px[i] != 255) return true;
    }
    return false;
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
      if (mounted) _say(photoPickProblem(e));
    } finally {
      _update(() => _picking = false);
    }
    if (file == null) return;
    // Looked at again after the wait: something may have started meanwhile.
    if (!mounted || _busy) return _discard(file);
    // The gallery file is the user's: only the picker's copy goes
    // ([CaptureServices.discardPhoto]).
    await _scan(file, ownsFile: false);
  }

  /// The photo to cut-out, then to the matcher, then to the add or the list.
  Future<void> _scan(File photo, {required bool ownsFile}) async {
    _update(() {
      _working = true;
      _notice = null;
    });
    try {
      var result = _square
          ? null
          : await widget.services.pipeline.makeStandard(
              photo,
              seedName: 'scan-${_seq++}',
            );
      if (!mounted) return;
      // The wait may have ended while the photo was being cut: no new wait.
      if (result is PhotoUnavailable && (_square || !result.downloading)) {
        _goWithoutCutout();
        result = null;
      }
      // A newer picture takes the place of the one held, unless it is a shot
      // of ours that could not be looked at either.
      final held = _held;
      final waits = result is PhotoUnavailable && result.downloading;
      if (held != null && !(ownsFile && waits)) {
        _held = null;
        if (held.path != photo.path) _discard(held);
      }
      switch (result) {
        case null:
          final png = await _squareOf(photo, shot: ownsFile);
          if (mounted) await _match(png, gallery: !ownsFile, square: true);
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
          // The user's own file stays; a shot of ours is deleted below.
          if (!ownsFile) _held = photo;
          _waitForModule();
          // With the camera off, the wait itself is told only here.
          if (phase == CameraPhase.failed) _say(_waitText);
        case PhotoFailed():
          _say(Strings.scanCutoutFailed);
      }
    } catch (e) {
      // The pipeline promises never to throw; if it does, the screen lives on.
      diagnostics?.event('scan failed: $e');
      if (mounted) {
        _say(_square ? Strings.scanNoMatch : Strings.scanCutoutFailed);
      }
    } finally {
      if (ownsFile) {
        unawaited(photo.delete().then<void>((_) {}, onError: (Object _) {}));
      } else if (_held?.path != photo.path) {
        _discard(photo);
      }
      _update(() => _working = false);
    }
  }

  /// The part of [photo] to look at without the cut-out: what was under the
  /// outline for a [shot], else the middle.
  Future<Uint8List> _squareOf(File photo, {required bool shot}) {
    final view = _view;
    final outline = _outline;
    return widget.services.pipeline.squareCrop(
      photo,
      region: shot && view != null
          ? (aspect) =>
                OutlineGeometry.outlineRegion(view, aspect, outline: outline)
          : null,
    );
  }

  void _discard(File photo) => unawaited(widget.services.discardPhoto(photo));

  void _say(String message, {List<String>? joints}) {
    _noticeTimer?.cancel();
    _noticeTimer = Timer(noticeHold, () {
      if (mounted) setState(() => _notice = null);
    });
    setState(() {
      _notice = message;
      _noticeJoints = joints;
    });
  }

  /// The manual path's answer: the list of likely mugs.
  Future<void> _match(
    Uint8List png, {
    required bool gallery,
    bool square = false,
  }) async {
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
    // Without the cut-out nothing has checked that there is a mug at all: a
    // low score shows no mugs, as in the live view.
    final low =
        square &&
        (result.top.isEmpty ||
            result.top.first.score < ScanDecider.stripScoreBox);
    if (mugs.isEmpty || low) {
      _say(Strings.scanNoMatch);
      return;
    }
    final sure =
        (square ? _squareRule : _photoRule).asksOnOneLook(result) &&
        result.top.first.mugId == mugs.first.id;
    _openChoices(
      _Choices(
        mugs,
        result,
        png: png,
        sure: sure ? mugs.first.id : null,
        gallery: gallery,
        square: square,
      ),
    );
  }

  // ---------------------------------------------------------------- the add

  /// Adds [mug] with [png] as its photo; or, from the live loop, with [cutout]
  /// whose style C photo is baked in the background. For an owned mug asks
  /// first whether it is another copy. [learn] is the look to keep as the
  /// mug's own reference, unless the phone already knows it that well
  /// ([known], see [_knows]). [gallery]: from a gallery photo. [square]: the
  /// picture is no cut-out, and is kept as it is. [sure]: the mug the app was
  /// sure it saw in [result]; when the user picked another one, its own
  /// reference was wrong ([_forgetWrong]). [lookSquare]: [live] was looked at
  /// without the cut-out.
  Future<void> _addMug(
    Mug mug, {
    Uint8List? png,
    RgbaImage? cutout,
    FrameMatched? live,
    Float32List? learn,
    bool known = false,
    bool gallery = false,
    bool square = false,
    MatchResult? result,
    String? sure,
    bool lookSquare = false,
  }) async {
    final adder = _adder!;
    final m = widget.matcher;
    if (learn != null && (_unfit[learn] ?? false)) learn = null;
    // Whatever way it was picked, and also when the user keeps the one they
    // have: the mug is likely still in the outline and is not asked about
    // again until it has been away. A gallery photo is of another moment: the
    // mug in the outline keeps its cool-down.
    if (!gallery) {
      _decider.dealtWith(
        mug.id,
        taught: learn != null && m is LearningMatcher,
        read: sure,
      );
    }
    if (adder.store.readOnly) {
      // Nothing is saved in this session: an add would only look kept.
      _say(
        adder.store.swapping
            ? Strings.mugsBusy
            : Strings.collectionLocked(moveFailed: adder.store.moveFailed),
      );
      return;
    }
    if (adder.owns(mug.id)) {
      if (adder.atCopyLimit(mug.id)) {
        _say(Strings.scanCopyLimit(mug.localName), joints: mug.nameJoints);
        return;
      }
      _update(() => _asking = true);
      _holdUndo(true);
      final bool more;
      try {
        more = await showPencilConfirm(
          context,
          title: Strings.scanHaveTitle(mug.localName),
          heading: Builder(
            builder: (context) => Semantics(
              header: true,
              child: WholeName(
                Strings.scanHaveTitle(mug.localName),
                joints: mug.nameJoints,
                style: context.pencil.sectionTitle,
              ),
            ),
          ),
          message: Strings.scanHaveBody,
          confirmLabel: Strings.scanHaveYes,
          cancelLabel: Strings.scanHaveNo,
          loses: false,
        );
      } finally {
        if (mounted) {
          _update(() => _asking = false);
          _holdUndo(false);
        }
      }
      if (!more || !mounted) return;
    }
    // Removed, and its Undo still up: the mug comes back as it was (its note,
    // photo and copies), as when it is marked anywhere else.
    final back = bringBackRemoved(context, adder.store, mug.id);
    final added = await adder.add(
      mug.id,
      png,
      cutout: !square,
      broughtBack: back,
    );
    if (!mounted) return;
    unawaited(HapticFeedback.selectionClick());
    _armUndo();
    // The user said which mug this live look shows: the phone keeps the look
    // as that mug's own reference, so its next scan can be sure at once. Only
    // now that the add happened: a declined copy changes no reference.
    if (result != null) _forgetWrong(added, result, sure, mug);
    if (learn != null && m is LearningMatcher) {
      if (!known) {
        _learned[added] = (mug.id, learn);
        _whileSaving((m as LearningMatcher).learn(mug.id, learn));
        diagnostics?.event('own reference kept: ${mug.id}');
      }
    }
    _update(() {
      _added.add(added);
      _undoable = added;
      _undoLook = live == null
          ? null
          : (
              result: result ?? live.result,
              cutout: live.cutout,
              sure: sure,
              square: lookSquare,
            );
    });
    if (added.photoFailed) _sayPhotoLost(added);
    if (cutout != null && !added.photoSaved) {
      _bakeInBackground(added, cutout, square: square);
    }
  }

  /// Says that the user's own photo of [added] is not kept. Nothing is said
  /// after Undo, or when the mug has a photo all the same.
  void _sayPhotoLost(ScanAdded added) {
    if (!mounted || _undone.contains(added)) return;
    if (_adder!.store.value.entryOf(added.mugId)?.photo != null) return;
    _photoLost = true;
    final mug = CatalogScope.of(context).catalog?.mugs
        .where((m) => m.id == added.mugId)
        .firstOrNull;
    _say(
      // Only a picture that is on the phone is there instead.
      mug != null && mugSourceOf(context, mug).image != null
          ? Strings.scanOwnPhotoFailed
          : Strings.scanOwnPhotoFailedNoPicture,
    );
  }

  /// Bakes the user's own picture from [cutout] and attaches it to [added],
  /// while the loop goes on. An Undo before it is done drops it.
  /// With [square] a picture that is no cut-out is kept as it is.
  void _bakeInBackground(
    ScanAdded added,
    RgbaImage cutout, {
    bool square = false,
  }) {
    final adder = _adder!;
    late final Future<void> job;
    job = () async {
      try {
        final best = await _best(cutout);
        // A box-crop look is an opaque square: when the full cut failed too,
        // there is no cut-out of the user's photo to keep. Say so instead of
        // dropping it without a word (review of #157).
        if (square && !_hasAlpha(best)) {
          await adder.attachPhoto(
            added,
            await widget.services.pipeline.squarePng(best),
            cancelled: () => _undone.contains(added),
            cutout: false,
          );
          if (added.photoFailed) _sayPhotoLost(added);
          return;
        }
        if (!_hasAlpha(best)) {
          diagnostics?.event('own photo: no cut-out, added without it');
          _sayPhotoLost(added);
          return;
        }
        final r = await widget.services.pipeline.bakeCutout(
          best,
          seedName: 'scan-${_seq++}',
        );
        if (r is! PhotoReady || !r.cutout) return _sayPhotoLost(added);
        if (_undone.contains(added)) return;
        // The adder notes the photo on [added] itself. An Undo during the
        // save removes the file itself once the saved collection no longer
        // points at it (it waits for this save in the lock of the mug).
        await adder.attachPhoto(
          added,
          r.png,
          cancelled: () => _undone.contains(added),
        );
        if (added.photoFailed) _sayPhotoLost(added);
      } catch (e) {
        diagnostics?.event('photo bake failed: $e');
        _sayPhotoLost(added);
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

  /// Holds the Undo chip's countdown while the question, the list or the search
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
    // so the user gets the list of likely mugs at once, not a dead end. With
    // the next mug's strip on screen, the Undo is all that happens.
    final look = _undoLook;
    _undoLook = null;
    if (look != null && !_busy && _strip.isEmpty) {
      _openChoices(
        _Choices(
          _likely(look.result),
          look.result,
          cutout: look.cutout,
          sure: look.sure,
          square: look.square,
          offerOwn: false,
        ),
      );
    }
    final learned = _learned[added];
    final m = widget.matcher;
    if (learned != null && m is LearningMatcher) {
      unawaited((m as LearningMatcher).unlearn(learned.$1, learned.$2));
    }
    final dropped = _dropped[added];
    if (dropped != null && m is LearningMatcher) {
      final learner = m as LearningMatcher;
      unawaited(
        dropped.$2.then((v) => v == null ? null : learner.learn(dropped.$1, v)),
      );
    }
    await _adder!.undo(added);
  }

  // ----------------------------------------------------- the strip and sheets

  /// How near a look must be to one of [mug]'s own references to teach the
  /// phone nothing new: a near-copy would push out an older, more useful one
  /// (a mug keeps three).
  static const double knownScore = 0.95;

  static bool _knows(MatchResult result, Mug mug) => result.top.any(
    (c) => c.mugId == mug.id && c.personal && c.score >= knownScore,
  );

  /// The app was sure of [sure] from the phone's own reference, and the user
  /// says it is [picked]: that reference was wrong, or it would lead the same
  /// wrong way each time. An Undo of [added] keeps it again.
  void _forgetWrong(
    ScanAdded added,
    MatchResult result,
    String? sure,
    Mug picked,
  ) {
    final m = widget.matcher;
    final look = result.vector;
    if (sure == null || sure == picked.id || look == null) return;
    if (!result.top.any((t) => t.mugId == sure && t.personal)) return;
    if (m is! LearningMatcher) return;
    final gone = (m as LearningMatcher).forget(sure, look);
    _dropped[added] = (sure, gone);
    _whileSaving(gone);
    diagnostics?.event('own reference dropped: $sure');
  }

  /// Keeps the camera's frames unread until [save] is done.
  void _whileSaving(Future<void> save) {
    _saving++;
    unawaited(
      save.whenComplete(() {
        _saving--;
        if (mounted) unawaited(_syncStream());
      }),
    );
  }

  /// The five likeliest mugs of [result], without [except].
  List<Mug> _likely(MatchResult result, [Set<String> except = const {}]) => [
    for (final c in result.top.where((c) => !except.contains(c.mugId)).take(5))
      if (_mug(c.mugId) case final Mug m) m,
  ];

  /// The strip's "Search": the whole catalog by name.
  void _openSearch() {
    _searchLook = _stripResult ?? _lastMatched?.result;
    _searchSure = _stripSure;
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
    final look = _searchLook;
    final sure = _searchSure;
    _update(() {
      _searching = false;
      _searchLook = null;
      _working = true;
    });
    _holdUndo(false);
    try {
      await _addMug(
        mug,
        learn: look?.vector,
        known: look != null && _knows(look, mug),
        result: look,
        sure: sure,
      );
    } finally {
      if (mounted) _update(() => _working = false);
    }
  }

  /// The search closed without a pick: back to the live loop.
  void _closeSearch() {
    _update(() {
      _searching = false;
      _searchLook = null;
    });
    _holdUndo(false);
  }

  /// The strip's "More": the top 5 of the look the strip came from, without
  /// what was turned down.
  void _more() {
    final m = _lastMatched;
    if (m == null) return;
    final result = _stripResult ?? m.result;
    _openChoices(
      _Choices(
        _likely(result, _decider.refused),
        result,
        cutout: m.cutout,
        live: m,
        sure: _stripSure,
        square: _stripSquare,
      ),
    );
  }

  /// The strip's "Scan again": the strip goes and the loop looks again.
  void _scanAgain() {
    // The mug the app was sure of is not it: else the same three would be back
    // at once on a still mug.
    if (_stripSure case final String sure) _decider.turnDown(sure);
    _decider.pause();
    _seenAt = null;
    _gate.reset();
    _epoch++;
    _update(() {
      _strip = const [];
      _stripResult = null;
    });
  }

  void _openChoices(_Choices choices) {
    _update(() {
      _notice = null;
      _strip = const [];
      _stripResult = null;
      _choices = choices;
    });
    _holdUndo(true);
  }

  /// A mug tapped in the strip: added with the catalog picture.
  void _pickFromStrip(Mug mug) {
    final m = _lastMatched;
    if (m == null || _busy) return;
    unawaited(_addFromStrip(mug, m));
  }

  Future<void> _addFromStrip(Mug mug, FrameMatched m) async {
    final result = _stripResult ?? m.result;
    final sure = _stripSure;
    // The strip goes and the screen stays busy in one step, so the camera
    // stream does not start and stop again around the add.
    _update(() {
      _strip = const [];
      _stripResult = null;
      _working = true;
    });
    try {
      await _addMug(
        mug,
        live: m,
        learn: result.vector,
        known: _knows(result, mug),
        result: result,
        sure: sure,
        lookSquare: _stripSquare,
      );
    } finally {
      if (mounted) _update(() => _working = false);
    }
  }

  /// A mug tapped in the list. With [own] the user's picture is kept as the
  /// mug's photo: a live look is cut again from the whole frame, at full
  /// resolution, and baked in the background.
  Future<void> _choose(Mug mug, {required bool own}) async {
    // A second tap on the closing list.
    final c = _choices;
    if (c == null) return;
    _update(() {
      _choices = null;
      _working = true;
    });
    _holdUndo(false);
    final frame = c.live?.frame;
    final region = c.live?.region;
    final cutout = own ? c.cutout : null;
    if (cutout != null && frame != null && region != null) {
      _sharper[cutout] = _analyzer.cutPhoto(frame, region);
    }
    try {
      await _addMug(
        mug,
        png: own ? c.png : null,
        cutout: cutout,
        live: c.live,
        learn: c.vector,
        known: _knows(c.result, mug),
        gallery: c.gallery,
        square: own && c.square,
        result: c.result,
        sure: c.sure,
        lookSquare: c.square,
      );
    } finally {
      if (mounted) _update(() => _working = false);
    }
  }

  void _noneOfThese() {
    // As in [_scanAgain]; a gallery photo says nothing about the outline.
    final c = _choices;
    if (c != null && !c.gallery) {
      if (c.sure case final String sure) _decider.turnDown(sure);
    }
    _update(() => _choices = null);
    _holdUndo(false);
  }

  /// How long leaving waits for the user's own photos: a full-resolution cut
  /// may take up to its 8 s timeout, and bakes run one after another.
  static const Duration bakeWait = Duration(seconds: 20);

  /// Waits for the photos still being baked (up to [bakeWait]), with
  /// "finishing" shown, so a mug added with "my own photo" keeps it, then
  /// runs [then]. A photo lost during the wait keeps the page open, so that
  /// its message is seen; the next try leaves.
  Future<void> _afterBakes(VoidCallback then) async {
    // One way out only: a second tap on X (or Done) while the first waits for
    // the bakes must not pop a second route.
    if (_leaving) return;
    _leaving = true;
    if (_bakes.isNotEmpty) {
      _update(() => _finishing = true);
      _photoLost = false;
      try {
        await Future.wait(_bakes.toList())
            .timeout(bakeWait, onTimeout: () => const []);
      } catch (_) {
        // A failed bake is noted by the bake itself.
      }
      if (_photoLost) {
        _leaving = false;
        return _update(() => _finishing = false);
      }
    }
    if (mounted) then();
  }

  void _close() => unawaited(_afterBakes(() => Navigator.of(context).pop()));

  /// The system Back closes what lies over the camera, one thing a press; the
  /// strip is part of the page. With nothing open it leaves as [_close] does.
  void _back() {
    if (_searching) return _closeSearch();
    if (_choices != null) return _noneOfThese();
    _close();
  }

  /// The other way to add a mug, from the camera-off page. Find takes this
  /// page's place; mugs added from gallery photos are saved already.
  void _findByName() => unawaited(
    _afterBakes(() {
      final navigator = Navigator.of(context);
      widget.fromFind
          ? navigator.pop()
          : navigator.pushReplacementNamed(AppRoutes.find);
    }),
  );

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

  /// Without the cut-out the mug has to fill the outline.
  String get _hint => _square ? Strings.scanHintFill : Strings.scanHint;

  /// The text of the status pill and whether it is the "working" one, or null
  /// for no pill.
  (String, bool)? get _status {
    if (_asking || _choices != null || _searching) {
      return null;
    }
    if (_working) return (Strings.scanLooking, true);
    if (_picking && fetchingPhoto.value) return (Strings.fetchingPhoto, true);
    final notice = _notice ?? _offReason;
    if (notice != null) return (notice, false);
    if (phase != CameraPhase.ready) return null;
    return switch (_pill) {
      ScanPill.fit => (_hint, false),
      ScanPill.hold => (Strings.scanHold, false),
      ScanPill.looking when _noMug => (_hint, false),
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
    final undoable = _undoable;
    final undoMug = undoable == null ? null : _mug(undoable.mugId);
    // The Undo chip is away while a question or a list is open, which it
    // would cover; its clock is held meanwhile ([_holdUndo]).
    final showUndo = undoMug != null && _choices == null && !_searching;
    var status = _status;
    // While the camera opens there is one thing to read: why it asks, or what
    // became of a photo.
    final openingSays = _working || fetchingPhoto.value || _notice != null;
    final chip = showUndo
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.m),
            child: _UndoChip(mug: undoMug, copy: undoable!.copy, onUndo: _undo),
          )
        : null;
    // With the likely mugs on screen the chip scrolls with them, and the status
    // gives its room away: nothing is looked for while they show.
    final listed = !busy && _strip.isNotEmpty && phase == CameraPhase.ready;
    final chipInList = chip != null && listed;
    if (listed && _notice == null && _offReason == null) status = null;
    final base = switch (phase) {
      CameraPhase.failed || CameraPhase.opening => const SizedBox.shrink(),
      _ => _Viewfinder(gateway: _camera, onSize: (size) => _view = size),
    };
    // With the camera off, that it is getting ready is beside the point.
    final offNote =
        _gettingReady && _notice == null && !_working && !fetchingPhoto.value
        ? null
        : status;
    // Below the top bar: the live controls, or why there is no camera.
    final controls = switch (phase) {
      // The status shows here too, so the gallery path has feedback.
      // The top bar has the Close button.
      CameraPhase.failed => CameraProblem(
        failure: failure,
        note: offNote == null
            ? null
            : _StatusCard(
                text: offNote.$1,
                joints: offNote.$1 == _notice ? _noticeJoints : null,
                working: offNote.$2 && !_asking,
              ),
        extra: [
          PencilButton(
            key: const ValueKey('scan-find'),
            glyph: PencilGlyph.search,
            index: 2,
            primary: false,
            onPressed: _findByName,
            label: Strings.addListTitle,
          ),
          PencilButton(
            key: const ValueKey('scan-gallery'),
            index: 1,
            primary: false,
            onPressed: busy ? null : _pickFromGallery,
            label: Strings.scanChoosePhoto,
          ),
        ],
      ),
      CameraPhase.opening =>
        !openingSays
            ? const CameraOpening()
            : status == null
            ? null
            : _StatusPill(text: status.$1, working: status.$2 && !_asking),
      _ => _Controls(
        busy: busy,
        status: status,
        strip: busy ? const [] : _strip,
        undo: chipInList ? chip : null,
        fake: widget.matcher is FakeMugMatcher,
        onShoot: _gettingReady ? null : _shoot,
        onGallery: busy ? null : _pickFromGallery,
        onStrip: _pickFromStrip,
        onScanAgain: _scanAgain,
        onMore: _more,
        onSearch: _openSearch,
        // Wherever the camera cannot recognise a mug, or is less sure of it.
        onFindByName:
            !busy &&
                _strip.isEmpty &&
                (_gettingReady || _square || _offReason != null)
            ? _findByName
            : null,
      ),
    };
    // The readout covers the view: on only when asked for with
    // `--dart-define=MUKI_DIAG_OVERLAY=true`. MUKI_DIAGNOSTICS alone only
    // logs, so a test build can be read from logcat with a clean camera.
    final diagnosticsReadout = const bool.fromEnvironment('MUKI_DIAG_OVERLAY')
        ? widget.services.diagnostics
        : null;
    // Leaving by the back gesture waits for the photo bake of the last add, as
    // the close button does, so the mug keeps its own picture.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: CameraBars(
        child: Scaffold(
          backgroundColor: colors.inkFixed,
          body: SafeArea(
            child: CustomMultiChildLayout(
              delegate: _UnderBar(
                textFactor: UiScale.textFactorOf(context),
                listed: _strip.isNotEmpty || _choices != null || _searching,
                onOutline: (rect) => _outline = rect,
              ),
              children: [
                LayoutId(id: _Slot.view, child: base),
                if (phase == CameraPhase.ready || phase == CameraPhase.taking)
                  LayoutId(
                    id: _Slot.outline,
                    child: _Outline(
                      locked:
                          _pill == ScanPill.looking || _pill == ScanPill.done,
                    ),
                  ),
                // Only in a phone test build; below the buttons and the undo chip.
                if (diagnosticsReadout != null)
                  LayoutId(
                    id: _Slot.readout,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 80),
                        child: FractionallySizedBox(
                          widthFactor: 0.6,
                          child: DiagnosticsPanel(
                            diagnostics: diagnosticsReadout,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (controls != null)
                  LayoutId(id: _Slot.controls, child: controls),
                if (_choices != null || _searching)
                  LayoutId(
                    id: _Slot.scrim,
                    child: _Scrim(
                      // A touch beside a list closes it.
                      onTap: _searching ? _closeSearch : _noneOfThese,
                      scrimKey: _searching
                          ? null
                          : const ValueKey('scan-scrim'),
                    ),
                  ),
                if (_choices case final _Choices choices)
                  LayoutId(
                    id: _Slot.choices,
                    child: ScanChoiceSheet(
                      mugs: choices.mugs,
                      offerOwn: choices.offerOwn,
                      onPick: _choose,
                      onNone: _noneOfThese,
                    ),
                  ),
                if (_searching)
                  LayoutId(
                    id: _Slot.search,
                    child: ScanSearchSheet(
                      onPick: _pickFromSearch,
                      onClose: _closeSearch,
                    ),
                  ),
                LayoutId(
                  id: _Slot.bar,
                  child: _TopBar(
                    count: _added.length,
                    // Very large text: the likely mugs need the line the count
                    // takes.
                    quiet: _isCompact(context) && chipInList,
                    onClose: _close,
                    onDone: busy ? null : _done,
                    // With no camera and nothing added, Done is a second Close.
                    showDone: phase != CameraPhase.failed || _added.isNotEmpty,
                  ),
                ),
                if (chip != null && !chipInList)
                  LayoutId(
                    id: _Slot.undo,
                    child: Align(alignment: Alignment.topCenter, child: chip),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
