import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/camera_gateway.dart';
import '../../data/capture_diagnostics.dart';
import '../../data/fake_mug_matcher.dart';
import '../../data/photo_pipeline.dart';
import '../../data/scan_adder.dart';
import '../../logic/mug_matcher.dart';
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
import 'scan_summary_screen.dart';

/// Quick scan: point the camera at one mug, and the app finds it in the
/// catalog and adds it to the collection with all its catalog data, keeping
/// the photo as the user's own style C cut-out, then is ready for the next.
///
/// A matcher that is sure ([MatchResult.autoAdd]) adds the mug at once and
/// shows an Undo chip for a few seconds and the running count. Otherwise the
/// top five come up to pick from, with "None of these". A mug already owned is
/// asked about first ("add another copy?"); a wishlist mug moves to owned.
/// A photo from the gallery goes the same way, which also makes the screen
/// testable without a camera. Done ends the session and shows what was added.
///
/// The camera lifecycle is the guided capture's ([CameraSession]); the cutout
/// and the bake are the "my photo" pipeline's ([PhotoPipeline]).
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.services, required this.matcher});

  final CaptureServices services;
  final MugMatcher matcher;

  /// Opens the scan screen, if the phone has the photo services and a matcher
  /// ([RecognitionScope]); else nothing happens.
  static Future<void> open(BuildContext context) {
    final services = CaptureScope.of(context);
    final matcher = RecognitionScope.maybeOf(context);
    if (services == null || matcher == null) return Future.value();
    return Navigator.of(context).push<void>(
      PageTurnRoute<void>(
        settings: const RouteSettings(name: '/scan'),
        builder: (_) => ScanScreen(services: services, matcher: matcher),
      ),
    );
  }

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen>
    with WidgetsBindingObserver, CameraSession<ScanScreen> {
  late final CameraGateway _camera = widget.services.camera();

  @override
  CameraGateway get gateway => _camera;

  @override
  CaptureDiagnostics? get diagnostics => widget.services.diagnostics;

  ScanAdder? _adder;

  /// True while a photo is being cut out and looked up.
  bool _working = false;

  /// True from the shutter tap until its photo is back, and while the gallery
  /// picker is open: no second scan may start in either.
  bool _shooting = false;
  bool _picking = false;

  /// True while a scan, a shot, the picker, the question or the list holds the
  /// screen: the shutter, Gallery and Done wait.
  bool get _busy =>
      _working || _shooting || _picking || _asking || _choices != null;

  /// Why the last scan added nothing, or null.
  String? _notice;

  /// The likely mugs to pick from, and the cut-out they are for, or null.
  List<Mug>? _choices;
  Uint8List? _choicePng;

  /// True while the "another copy?" question is on screen.
  bool _asking = false;

  /// What this session added, oldest first.
  final List<ScanAdded> _added = [];

  /// The add the Undo chip is for, and its timer.
  ScanAdded? _undoable;
  Timer? _undoTimer;

  int _seq = 0;

  Catalog? _catalogOf;
  Map<String, Mug> _byId = const {};

  @override
  void initState() {
    super.initState();
    initCamera();
    // The segmenter warms up while the user frames the first mug.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.services.pipeline.segmenter.warmUp());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _adder ??= ScanAdder(
      store: CollectionScope.storeOf(context),
      photos: widget.services.photos,
    );
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    final pipeline = widget.services.pipeline;
    unawaited(pipeline.segmenter.release());
    pipeline.cancelBake();
    disposeCamera();
    super.dispose();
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

  // ---------------------------------------------------------------- a scan

  Future<void> _shoot() async {
    if (_busy) return;
    setState(() => _shooting = true);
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
        setState(() => _shooting = false);
        shotHandled();
      }
    }
  }

  Future<void> _pickFromGallery() async {
    if (_busy) return;
    setState(() => _picking = true);
    File? file;
    try {
      file = await widget.services.pickPhoto();
    } catch (e) {
      diagnostics?.event('gallery pick failed: $e');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    // Looked at again after the wait: something may have started meanwhile.
    if (file == null || !mounted || _busy) return;
    // The gallery file is the user's: never deleted here.
    await _scan(file, ownsFile: false);
  }

  /// The photo to cut-out, then to the matcher, then to the add or the list.
  Future<void> _scan(File photo, {required bool ownsFile}) async {
    setState(() {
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
            await _match(png);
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
      if (mounted) setState(() => _working = false);
    }
  }

  void _say(String message) => setState(() => _notice = message);

  Future<void> _match(Uint8List png) async {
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
    } else if (result.autoAdd && result.top.first.mugId == mugs.first.id) {
      await _addMug(mugs.first, png);
    } else {
      setState(() {
        _choices = mugs;
        _choicePng = png;
      });
      _holdUndo(true);
    }
  }

  /// Adds [mug]; for an owned one asks first whether it is another copy.
  Future<void> _addMug(Mug mug, Uint8List png) async {
    final adder = _adder!;
    if (adder.owns(mug.id)) {
      if (adder.atCopyLimit(mug.id)) {
        _say(Strings.scanCopyLimit(mug.name));
        return;
      }
      setState(() => _asking = true);
      _holdUndo(true);
      final bool more;
      try {
        more = await showPencilConfirm(
          context,
          title: Strings.scanHaveTitle(mug.name),
          message: Strings.scanHaveBody,
          confirmLabel: Strings.scanHaveYes,
          cancelLabel: Strings.scanHaveNo,
        );
      } finally {
        if (mounted) {
          setState(() => _asking = false);
          _holdUndo(false);
        }
      }
      if (!more || !mounted) return;
    }
    final added = await adder.add(mug.id, png);
    if (!mounted) return;
    _armUndo();
    setState(() {
      _added.add(added);
      _undoable = added;
    });
  }

  /// Starts the Undo chip's whole countdown over.
  void _armUndo() {
    _undoTimer?.cancel();
    _undoTimer = Timer(MotionSpecs.noteHoldUndo, _forgetUndo);
  }

  /// Holds the Undo chip's countdown while the question or the list is on
  /// screen, so the chip never runs out behind them; when they close, it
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
    if (mounted && _undoable != null) setState(() => _undoable = null);
  }

  Future<void> _undo() async {
    final added = _undoable;
    if (added == null) return;
    _undoTimer?.cancel();
    setState(() {
      _undoable = null;
      _added.remove(added);
    });
    await _adder!.undo(added);
  }

  Future<void> _choose(Mug mug) async {
    final png = _choicePng;
    if (png == null) return;
    setState(() {
      _choices = null;
      _choicePng = null;
      _working = true;
    });
    _holdUndo(false);
    try {
      await _addMug(mug, png);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _noneOfThese() {
    setState(() {
      _choices = null;
      _choicePng = null;
    });
    _holdUndo(false);
  }

  void _close() => Navigator.of(context).pop();

  void _done() {
    if (_added.isEmpty) return _close();
    final added = List<ScanAdded>.of(_added);
    Navigator.of(context).pushReplacement(
      PageTurnRoute<void>(
        settings: const RouteSettings(name: '/scan/done'),
        builder: (_) => ScanSummaryScreen(added: added),
      ),
    );
  }

  // ---------------------------------------------------------------- the view

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    // Reading the catalog here rebuilds the screen when it loads.
    CatalogScope.of(context);
    final busy = _busy;
    // What the scan is doing or why it added nothing; the question and the
    // list speak for themselves.
    final status = _asking || _choices != null
        ? null
        : _working
        ? Strings.scanLooking
        : _notice;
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
        // The hint gives way to the status, the question and the list.
        showHint: status == null && !_asking && _choices == null,
        fake: widget.matcher is FakeMugMatcher,
        onShoot: _shoot,
        onGallery: busy ? null : _pickFromGallery,
      ),
    };
    // The readout covers the view: on only when asked for with
    // `--dart-define=MUKI_DIAGNOSTICS=true`, not by a debug build alone.
    final diagnosticsReadout = const bool.fromEnvironment('MUKI_DIAGNOSTICS')
        ? widget.services.diagnostics
        : null;
    final undoable = _undoable;
    final undoMug = undoable == null ? null : _mug(undoable.mugId);
    return Scaffold(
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
            // In every branch: the camera may be off and the gallery still on.
            if (status != null)
              _StatusPill(text: status, working: _working && !_asking),
            if (_choices case final List<Mug> mugs)
              _ChoiceSheet(mugs: mugs, onPick: _choose, onNone: _noneOfThese),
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

/// The preview with the outline and hint, the gallery button and the shutter.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder({
    required this.gateway,
    required this.busy,
    required this.showHint,
    required this.fake,
    required this.onShoot,
    required this.onGallery,
  });

  final CameraGateway gateway;
  final bool busy;
  final bool showHint;

  /// A fake matcher is on (a debug build): say so on screen.
  final bool fake;
  final VoidCallback onShoot;
  final VoidCallback? onGallery;

  /// Share of the screen width the outline takes.
  static const double _outlineShare = 0.72;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreviewFill(gateway: gateway),
        LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth * _outlineShare;
            return Align(
              alignment: const Alignment(0, -0.2),
              child: IgnorePointer(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.m,
                  children: [
                    MugOutline(width: width),
                    if (showHint)
                      PencilCard(
                        key: const ValueKey('scan-hint'),
                        carriesText: false,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.m,
                          vertical: AppSpacing.s,
                        ),
                        child: Text(
                          Strings.scanHint,
                          textAlign: TextAlign.center,
                          style: text.bodyMedium,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.l),
            child: SizedBox(
              height: AppSizes.shutter,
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
                  CaptureShutter(enabled: !busy, onPressed: onShoot),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: fake
                          ? const Padding(
                              padding: EdgeInsets.only(right: AppSpacing.s),
                              // Developer text, English only: a debug build
                              // with a fake matcher adds random mugs.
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
          ),
        ),
      ],
    );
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
        ? Strings.scanCopyAdded(mug.name)
        : Strings.scanAdded(mug.name);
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
                          semanticLabel: mugs[i].name,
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
                                      mugs[i].name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodyLarge,
                                    ),
                                    if (Strings.mugMeta(
                                          mugs[i].year,
                                          mugs[i].series,
                                        )
                                        case final String meta)
                                      Text(meta, style: text.bodySmall),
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
