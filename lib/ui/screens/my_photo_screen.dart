import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/backup_service.dart';
import '../../data/photo_pipeline.dart';
import '../../data/photo_store.dart';
import '../../logic/subject_segmenter.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../capture_scope.dart';
import '../collection_scope.dart';
import '../motion/page_turn.dart';
import '../pencil/pencil.dart';
import '../routes.dart';
import '../ui_scale.dart';
import '../widgets/diagnostics_panel.dart';
import '../widgets/mug_image.dart';
import '../widgets/sub_page.dart';
import 'capture_screen.dart';
import 'settings/printed_panel.dart';

/// The "my photo" flow for one owned mug: the guided camera or the gallery, then the cutout
/// and the normalized picture with a short working state, then a preview with
/// Keep and Retake (with the reason on top after a failed save). If the cutout is unavailable or refused, the choice is
/// Retake or "Use the photo as it is" (a centre-cropped square, no cutout, no
/// shadow). A good cutout is baked into the style C paper cut-out (margin,
/// pencil edge, flat shadow), or, when that cannot be done, the print-card
/// picture. Keep saves `photos/<mug id>.webp` (`.png` where WebP cannot be made) and
/// its cut-out flag; the camera file is deleted
/// whatever happens, and a picked file is let go with
/// [CaptureServices.discardPhoto]. Needs [CaptureScope] services.
class MyPhotoScreen extends StatefulWidget {
  const MyPhotoScreen({super.key, required this.mugId});

  final String mugId;

  /// Opens the flow for the mug with [mugId].
  static Future<void> open(BuildContext context, String mugId) =>
      Navigator.of(context).push(
        AppRoutes.pageRoute(
          const RouteSettings(name: '/photo'),
          MyPhotoScreen(mugId: mugId),
        ),
      );

  @override
  State<MyPhotoScreen> createState() => _MyPhotoScreenState();
}

enum _Step { camera, working, choice, preview, saving }

class _MyPhotoScreenState extends State<MyPhotoScreen>
    with WidgetsBindingObserver {
  _Step _step = _Step.camera;

  /// The photo just taken or picked; let go when it is no longer needed.
  File? _shot;

  /// Set when [_shot] came from the gallery: it may be the user's own file, so
  /// this lets it go in place of deleting it.
  Future<void> Function(File file)? _discardPicked;

  /// The picture to keep, and whether it is the style C paper cut-out (else the
  /// print-card cutout, or the photo as it is).
  Uint8List? _png;
  bool _cutout = false;

  /// Why the last save of this picture failed, shown on the preview.
  String? _saveProblem;

  /// Why the user is asked to choose, for [_Step.choice].
  String _message = '';

  /// False when the photo as it is cannot be offered (it could not be read).
  bool _canUseAsIs = true;

  CaptureServices? get _services => CaptureScope.of(context);

  /// Asks for the model while it is being downloaded.
  Timer? _moduleTimer;

  /// The shot that waits for the model, or null.
  File? _waiting;

  static const Duration _moduleCheckEvery = Duration(seconds: 3);

  /// Checks made on this page. After [_moduleSlowAfter] of them, about two
  /// minutes, the text says it is still not ready.
  int _moduleChecks = 0;
  static const int _moduleSlowAfter = 40;

  String get _waitText => _moduleChecks < _moduleSlowAfter
      ? Strings.photoGettingReady
      : Strings.photoStillNotReady;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // After the first frame: the camera screen is pushed on top of this one,
    // and the segmenter warms up while the user frames the mug.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pipeline = _pipeline = _services?.pipeline;
      _visit = pipeline?.enter();
      unawaited(pipeline?.segmenter.warmUp());
      _capture();
    });
  }

  /// The pipeline and this visit to it, kept to stop a running bake and free
  /// the cutout when the screen leaves (the services cannot be looked up in
  /// [dispose]).
  PhotoPipeline? _pipeline;
  Object? _visit;

  /// Waits for the model and then makes the picture of [shot] by itself,
  /// while the user still sees "getting ready".
  void _waitForModule(File shot) {
    _waiting = shot;
    _moduleTimer?.cancel();
    // Nothing is asked in the background: the return to the app asks.
    final app = WidgetsBinding.instance.lifecycleState;
    if (app != null && app != AppLifecycleState.resumed) return;
    _moduleTimer = Timer(_moduleCheckEvery, () {
      _moduleChecks++;
      _checkModule(shot);
    });
  }

  Future<void> _checkModule(File shot) async {
    final segmenter = _pipeline?.segmenter;
    final state = segmenter is CheckableSegmenter
        ? await segmenter.checkInTime()
        : null;
    // Retaken or used as it is meanwhile: nothing to go on with.
    if (!mounted || _step != _Step.choice || !identical(shot, _waiting)) return;
    switch (state) {
      case SegmenterState.ready:
        await _process();
      case SegmenterState.downloading:
        if (_message != _waitText) setState(() => _message = _waitText);
        _waitForModule(shot);
      case SegmenterState.unavailable:
        _choose(Strings.photoNoCutout);
      case null:
        return;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _moduleTimer?.cancel();
    } else if (_waiting case final File shot) {
      _moduleTimer?.cancel();
      unawaited(_checkModule(shot));
    }
  }

  /// Ends the wait for the model.
  void _stopWaiting() {
    _waiting = null;
    _moduleTimer?.cancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _moduleTimer?.cancel();
    if (_visit case final Object visit) _pipeline?.leave(visit);
    _forgetShot();
    super.dispose();
  }

  void _forgetShot() {
    _stopWaiting();
    final file = _shot;
    final discard = _discardPicked;
    _shot = null;
    _discardPicked = null;
    if (file == null) return;
    if (discard != null) {
      unawaited(discard(file));
    } else {
      unawaited(file.delete().then<void>((_) {}, onError: (Object _) {}));
    }
  }

  Future<void> _capture() async {
    final services = _services;
    if (services == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _step = _Step.camera);
    // One camera per visit: a route builder may run again (a rotation, a new
    // window size) and must not make a second one.
    final camera = services.camera();
    // A shot comes back as its path, a picked photo as its file.
    final result = await Navigator.of(context).push<Object>(
      PageTurnRoute<Object>(
        settings: const RouteSettings(name: '/photo/camera'),
        builder: (_) => CaptureScreen(
          gateway: camera,
          openingText: Strings.captureOpening,
          hintText: Strings.captureHint,
          diagnostics: services.diagnostics,
          pickPhoto: services.pickPhoto,
          discardPhoto: services.discardPhoto,
        ),
      ),
    );
    if (!mounted) {
      if (result is File) {
        unawaited(services.discardPhoto(result));
      } else if (result is String) {
        unawaited(
          File(result).delete().then<void>((_) {}, onError: (Object _) {}),
        );
      }
      return;
    }
    if (result == null) {
      // The camera was closed: back to the picture there was, if any.
      if (_png != null) {
        setState(() => _step = _Step.preview);
      } else {
        Navigator.of(context).pop();
      }
      return;
    }
    _png = null;
    _cutout = false;
    _saveProblem = null;
    if (result is File) {
      _shot = result;
      _discardPicked = services.discardPhoto;
      services.diagnostics?.event('photo picked');
    } else {
      _shot = File(result as String);
      services.diagnostics?.event('photo taken');
    }
    await _process();
  }

  Future<void> _process() async {
    final services = _services;
    final shot = _shot;
    if (services == null || shot == null) return;
    _stopWaiting();
    setState(() => _step = _Step.working);
    final result = await services.pipeline.makeStandard(
      shot,
      seedName: widget.mugId,
    );
    if (!mounted) return;
    switch (result) {
      case PhotoReady(:final png, :final cutout):
        setState(() {
          _png = png;
          _cutout = cutout;
          _step = _Step.preview;
        });
      case PhotoRefused():
        _choose(Strings.photoRefused);
      case PhotoTimedOut():
        _choose(Strings.photoCutoutSlow);
      case PhotoUnavailable(downloading: true):
        _choose(_waitText);
        _waitForModule(shot);
      case PhotoUnavailable():
        _choose(Strings.photoNoCutout);
      case PhotoFailed():
        _choose(Strings.photoCutoutFailed);
    }
  }

  void _choose(String message, {bool canUseAsIs = true}) {
    setState(() {
      _message = message;
      _canUseAsIs = canUseAsIs;
      _step = _Step.choice;
    });
  }

  Future<void> _useAsIs() async {
    final services = _services;
    final shot = _shot;
    if (services == null || shot == null) return;
    _stopWaiting();
    setState(() => _step = _Step.working);
    try {
      final png = await services.pipeline.useAsItIs(shot);
      if (!mounted) return;
      setState(() {
        _png = png;
        _cutout = false;
        _step = _Step.preview;
      });
    } catch (e) {
      services.diagnostics?.event('as-is failed: $e');
      if (mounted) _choose(Strings.photoUnreadable, canUseAsIs: false);
    }
  }

  /// Opens the camera again. A good picture ([_png]) is kept until there is a
  /// new shot, so closing the camera does not lose it.
  Future<void> _retake() async {
    _forgetShot();
    await _capture();
  }

  Future<void> _keep() async {
    final services = _services;
    final png = _png;
    if (services == null || png == null) return;
    final store = CollectionScope.storeOf(context);
    setState(() {
      _saveProblem = null;
      _step = _Step.saving;
    });
    try {
      // The file, the entry and the removal of the old format (a PNG before
      // this one was WebP) happen under the lock of the mug, in this order:
      // the old file goes only after the collection is saved with the new path.
      // Not owned any more: nothing is written, so no file is overwritten for
      // an entry that will not point at it.
      bool allowed() => store.canSetPhoto(
        widget.mugId,
        PhotoStore.relativePath(widget.mugId),
      );
      if (!allowed()) throw StateError('the mug is not owned');
      final path = await services.photos.keep(
        widget.mugId,
        png,
        current: allowed,
        record: (path) => store.setPhoto(
          widget.mugId,
          path,
          at: DateTime.now().millisecondsSinceEpoch,
          cutout: _cutout,
        ),
        flush: store.flushChecked,
      );
      if (path == null) throw StateError('the mug is no longer owned');
    } catch (e) {
      services.diagnostics?.event('save failed: $e');
      // The picture stays, so that Keep can be tried again.
      if (mounted) {
        setState(() {
          _saveProblem = isPhoneFull(e)
              ? Strings.phoneFull
              : Strings.photoFailed;
          _step = _Step.preview;
        });
      }
      return;
    }
    services.diagnostics?.event('saved ${widget.mugId}');
    _forgetShot();
    // Back was pressed meanwhile: the page may still be sliding away, and a
    // second pop would close the page below.
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  /// Back on the finished picture: it is not saved yet, so ask. Closing the
  /// question stays on the picture.
  Future<void> _askToLeave() async {
    final keep = await showPencilDialog<bool>(
      context,
      builder: (context) => PencilNoteDialog(
        title: Strings.photoLeaveTitle,
        actions: pencilAnswers(
          no: Strings.photoKeep,
          onNo: () => Navigator.of(context).pop(true),
          yes: Strings.photoLeave,
          onYes: () => Navigator.of(context).pop(false),
          loses: true,
        ),
      ),
    );
    if (!mounted || keep == null) return;
    if (keep) {
      await _keep();
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      _Step.camera || _Step.working || _Step.saving => const _Working(),
      _Step.choice => _Choice(
        message: _message,
        onRetake: _retake,
        onUseAsIs: _canUseAsIs ? _useAsIs : null,
        asIsFirst: _message == Strings.photoNoCutout,
      ),
      _Step.preview => _Preview(
        png: _png!,
        cutout: _cutout,
        problem: _saveProblem,
        onKeep: _keep,
        onRetake: _retake,
      ),
    };
    final diagnostics = _services?.diagnostics;
    final page = SubPage.slivers(
      title: Strings.photoTitle,
      slivers: [SliverToBoxAdapter(child: body)],
    );
    // The readout only in a phone test build.
    final screen = diagnostics == null
        ? page
        : Stack(
            fit: StackFit.expand,
            children: [
              page,
              Align(
                alignment: Alignment.bottomCenter,
                child: DiagnosticsPanel(diagnostics: diagnostics),
              ),
            ],
          );
    return PopScope(
      canPop: _step != _Step.preview,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_askToLeave());
      },
      child: screen,
    );
  }
}

class _Working extends StatelessWidget {
  const _Working();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
      child: PrintedPanel(
        tint: PencilTint.lamp,
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Text(
          Strings.photoWorking,
          key: const ValueKey('photo-working'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}

/// What went wrong, read out by a screen reader when it appears.
class _Message extends StatelessWidget {
  const _Message(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: PrintedPanel(
        tint: PencilTint.lamp,
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Text(
          message,
          key: const ValueKey('photo-message'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.message,
    required this.onRetake,
    required this.onUseAsIs,
    this.asIsFirst = false,
  });

  final String message;
  final VoidCallback onRetake;
  final VoidCallback? onUseAsIs;

  /// This phone never cuts a mug out: another photo would change nothing, so
  /// the photo as it is leads.
  final bool asIsFirst;

  @override
  Widget build(BuildContext context) {
    final retake = PencilButton(
      key: const ValueKey('photo-retake'),
      primary: !asIsFirst,
      onPressed: onRetake,
      label: Strings.photoRetake,
      maxLines: 3,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.l,
        children: [
          _Message(message),
          // Retaking is the main tap; the photo as it is is the other way.
          if (!asIsFirst) retake,
          if (onUseAsIs != null)
            PencilButton(
              key: const ValueKey('photo-as-is'),
              index: 1,
              primary: asIsFirst,
              onPressed: onUseAsIs,
              label: Strings.photoUseAsIs,
              maxLines: 3,
            ),
          if (asIsFirst) retake,
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.png,
    required this.cutout,
    required this.problem,
    required this.onKeep,
    required this.onRetake,
  });

  final Uint8List png;
  final bool cutout;

  /// Why the picture was not saved, or null.
  final String? problem;
  final VoidCallback onKeep;
  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // The picture sits on a card: the card's padding comes off its side.
    final size = (width - SubPage.margin().horizontal - 2 * AppSpacing.m).clamp(
      160.0,
      340.0,
    );
    final stack = UiScale.textFactorOf(context) > BookTokens.stackTextScale;
    final retake = PencilButton(
      key: const ValueKey('photo-retake'),
      primary: false,
      // Two buttons share the line: less room at the sides keeps words whole.
      tight: true,
      onPressed: onRetake,
      label: Strings.photoRetake,
    );
    final keep = PencilButton(
      key: const ValueKey('photo-keep'),
      index: 1,
      tight: true,
      onPressed: onKeep,
      label: Strings.photoKeep,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.l),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.l,
        children: [
          // On top, where it is seen without scrolling.
          if (problem case final String message) _Message(message),
          Center(
            child: PencilCard(
              carriesText: false,
              child: Semantics(
                label: Strings.photoPreviewLabel,
                image: true,
                child: MugImage(
                  key: const ValueKey('photo-preview'),
                  image: MemoryImage(png),
                  size: size,
                  cutout: cutout,
                ),
              ),
            ),
          ),
          if (stack)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.s,
              children: [keep, retake],
            )
          else
            Row(
              spacing: AppSpacing.m,
              children: [
                Expanded(child: retake),
                Expanded(child: keep),
              ],
            ),
        ],
      ),
    );
  }
}
