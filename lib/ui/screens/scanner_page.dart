import 'dart:async';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/catalog_refresh.dart';
import '../../data/download_failure.dart';
import '../../data/image_pack_repository.dart';
import '../../data/recognition_repository.dart';
import '../../data/recognition_state.dart';
import '../../models/manifest.dart';
import '../../strings.dart';
import '../../theme/app_theme.dart';
import '../catalog_refresh_scope.dart';
import '../icons/pencil_icons.dart';
import '../image_pack_scope.dart';
import '../pencil/pencil.dart';
import '../recognition_files_scope.dart';
import '../recognition_scope.dart';
import '../routes.dart';
import '../widgets/download_block.dart';
import '../widgets/sub_page.dart';
import 'scan_screen.dart';

/// What the scan files weigh when the manifest does not say (yet).
const int _usualScannerBytes = 25000000;

/// The bytes to name for the camera's download.
int scannerDownloadBytes(RecognitionState state, Manifest? manifest) =>
    quickScanBytes(state, manifest) ??
    quickScanBytes(const RecognitionState(), manifest) ??
    _usualScannerBytes;

/// The page shown when the user asks for the camera and it cannot open yet: it
/// says why, how big the download is and that it happens once, gets it on a
/// tap, and opens the camera by itself when it is there. Finding by name is
/// always the other way. The mug pictures are offered below. Nothing big is
/// downloaded without a tap.
///
/// The download belongs to the app, not to this page: leaving the page does
/// not stop it.
class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key, this.fromFind = false});

  /// The camera was asked for on the Find page, so "Find by name" goes back
  /// there instead of opening a second one.
  final bool fromFind;

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  late RecognitionRepository _files;
  late CatalogRefresh _refresh;

  /// True while a tap's work runs.
  bool _busy = false;
  bool _asking = false;

  /// Counts taps on Get and Cancel: work of an earlier count is given up.
  int _run = 0;
  bool _ready = false;
  DownloadFailure? _problem;

  /// The files cannot be named because the app is too old for the manifest.
  bool _needsNewApp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _files = RecognitionFilesScope.of(context);
    _refresh = CatalogRefreshScope.of(context);
  }

  /// What is there already: files put on the phone meanwhile, a download that
  /// still runs, and the manifest, for the sizes (a small file).
  Future<void> _look() async {
    if (!mounted) return;
    final matcher = await RecognitionScope.reloadOf(context)?.call();
    if (!mounted) return;
    if (matcher != null) return _open();
    if (_files.value.downloading) return _get();
    if (_refresh.manifest?.model == null) await _refresh.checkNow();
  }

  /// The tap on Get: asks first on a connection that may cost money.
  Future<void> _tapGet(int bytes) async {
    if (_busy || _asking) return;
    _asking = true;
    try {
      if (!await mayDownload(context, bytes) || !mounted) return;
    } finally {
      _asking = false;
    }
    await _get();
  }

  /// Gets the files and opens the camera.
  Future<void> _get() async {
    if (_busy) return;
    final run = ++_run;
    bool given() => run != _run;
    // The server may have replaced the file that failed: ask what is there
    // now, or every try asks for the same one.
    final stale =
        _problem == DownloadFailure.other ||
        _files.value.failure == DownloadFailure.other;
    setState(() {
      _busy = true;
      _problem = null;
      _needsNewApp = false;
    });
    try {
      final reload = RecognitionScope.reloadOf(context);
      bool named() =>
          _refresh.manifest?.model != null &&
          _refresh.manifest?.vectors != null;
      if (stale || !named()) {
        await _refresh.checkNow();
        if (given()) return;
        if (!named()) {
          _problem = _refresh.state.failure ?? DownloadFailure.other;
          _needsNewApp = _refresh.state.error == Strings.catalogNeedsNewApp;
          return;
        }
      }
      await _files.download();
      if (given() || !_succeeded()) return;
      var matcher = await reload?.call();
      if (given()) return;
      // Files that are all there but make no scanner are broken (a half
      // updated pair, a damaged file): get them again.
      if (matcher == null && reload != null) {
        await _files.remove();
        if (given()) return;
        await _files.download();
        if (given() || !_succeeded()) return;
        matcher = await reload();
        if (given()) return;
      }
      if (matcher == null) {
        _problem = DownloadFailure.other;
        return;
      }
      if (mounted) _open();
    } finally {
      if (mounted && !given()) setState(() => _busy = false);
    }
  }

  bool _succeeded() {
    _problem = _files.value.failure;
    return _problem == null && _files.value.installed;
  }

  void _stop() {
    setState(() {
      _run++;
      _busy = false;
    });
    _files.cancel();
  }

  /// Puts the camera in this page's place, unless the user is elsewhere (then
  /// the page offers it).
  void _open() {
    setState(() => _ready = true);
    final here = ModalRoute.of(context)?.isCurrent ?? false;
    final state = WidgetsBinding.instance.lifecycleState;
    if (!here || (state != null && state != AppLifecycleState.resumed)) return;
    _openCamera();
  }

  void _find() {
    final navigator = Navigator.of(context);
    // Find takes this page's place: Back from it returns to where the camera
    // was asked for.
    widget.fromFind
        ? navigator.pop()
        : navigator.pushReplacementNamed(AppRoutes.find);
  }

  /// The camera takes this page's place: Back from it does not come here.
  void _openCamera() {
    final camera = ScanScreen.route(context, fromFind: widget.fromFind);
    if (camera != null) Navigator.of(context).pushReplacement(camera);
  }

  @override
  Widget build(BuildContext context) {
    final files = RecognitionFilesScope.of(context);
    final manifest = CatalogRefreshScope.of(context).manifest;
    final state = files.value;
    final bytes = scannerDownloadBytes(state, manifest);
    final downloading = state.downloading;
    final working = _busy || downloading;
    final problem = working ? null : _problem;
    final status = switch (null) {
      _ when _ready => Strings.scanReady,
      _ when downloading && state.percent != null => Strings.scanGetting(
        state.percent!,
      ),
      _ when working => Strings.scanGettingNoSize,
      _ => switch (problem) {
        null => null,
        _ when _needsNewApp => Strings.scanNeedsNewApp,
        DownloadFailure.offline => Strings.scanOffline,
        DownloadFailure.noSpace => Strings.scanNoSpace,
        DownloadFailure.other => Strings.scanFailed,
      },
    };
    // A screen reader is told the progress by quarters, not by every percent.
    final percent = state.percent;
    final said = !_ready && downloading && percent != null
        ? Strings.scanGetting(math.min(percent ~/ 25, 3) * 25)
        : status;
    return SubPage.slivers(
      title: Strings.scanSign,
      slivers: [
        SliverList.list(
          children: [
            if (!_ready) ...[
              _Heading(Strings.scanGetTitle),
              _Line(Strings.scanGetBody(Strings.megabytes(bytes))),
            ],
            if (status != null)
              Semantics(
                container: true,
                liveRegion: true,
                label: said,
                child: ExcludeSemantics(child: _Line(status, strong: true)),
              ),
            if (working && !_ready) ...[
              if (downloading && state.percent != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: DownloadStrip(percent: state.percent!),
                ),
              _Line(Strings.scanStayNote),
              _Button(
                key: const ValueKey('scanner-stop'),
                label: Strings.dialogCancel,
                primary: false,
                onPressed: _stop,
              ),
            ] else
              _Button(
                key: const ValueKey('scanner-get'),
                glyph: _ready ? PencilGlyph.camera : null,
                label: _ready
                    ? Strings.scanOpen
                    : problem == null
                    ? Strings.scanGet
                    : Strings.scanRetry,
                onPressed: _ready ? _openCamera : () => _tapGet(bytes),
              ),
            _Button(
              key: const ValueKey('scanner-find'),
              glyph: PencilGlyph.search,
              label: Strings.addListTitle,
              primary: false,
              index: 1,
              onPressed: _find,
            ),
            _Pictures(scannerBytes: bytes),
          ],
        ),
      ],
    );
  }
}

/// The mug pictures, offered with their real size. Shows nothing when the
/// catalog offers none or they were on the phone already.
class _Pictures extends StatefulWidget {
  const _Pictures({required this.scannerBytes});

  final int scannerBytes;

  @override
  State<_Pictures> createState() => _PicturesState();
}

class _PicturesState extends State<_Pictures> {
  /// True once they were asked for here, so their arrival is told.
  bool _asked = false;

  void _get(ImagePackRepository pack) {
    setState(() => _asked = true);
    unawaited(pack.download());
  }

  @override
  Widget build(BuildContext context) {
    final pack = ImagePackScope.of(context);
    final refresh = CatalogRefreshScope.of(context);
    final entry = refresh.manifest?.images;
    final state = pack.value;
    final installed = state.installedVersion != null;
    final bytes = entry?.bytes;
    if (installed
        ? !_asked
        : pack.restoring || bytes == null || !refresh.imagesEnabled) {
      return const SizedBox.shrink();
    }
    final size = bytes == null ? null : Strings.fileSize(bytes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!installed) ...[
          const SizedBox(height: AppSpacing.l),
          _Heading(Strings.picturesOfferTitle),
        ],
        DownloadBlock(
          id: 'pictures',
          downloading: state.downloading,
          percent: state.percent,
          onStop: pack.cancel,
          // The page says to stay, for the camera.
          meanwhile: false,
          wide: true,
          line: bytes == null
              ? null
              : Strings.picturesOfferBody(
                  // The pictures say the same size here as in Settings.
                  size!,
                  Strings.fileSize(bytes + widget.scannerBytes),
                ),
          problem: downloadProblem(state.failure),
          done: installed ? Strings.picturesHere : null,
          get: installed || size == null
              ? null
              : Strings.picturesGetShort(size),
          bytes: bytes,
          onGet: () => _get(pack),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: pencilLabelStyle(
          context,
          AppTextSizes.title,
          context.pencil.colors.ink,
          weight: AppFontWeights.title,
        ),
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.strong = false});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      text,
      style: pencilLabelStyle(
        context,
        AppTextSizes.bodyLarge,
        context.pencil.colors.ink,
        weight: strong ? AppFontWeights.title : AppFontWeights.body,
      ),
    ),
  );
}

/// A button over the whole width of the page.
class _Button extends StatelessWidget {
  const _Button({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.primary = true,
    this.index = 0,
  });

  final String label;
  final VoidCallback onPressed;
  final PencilGlyph? glyph;
  final bool primary;
  final int index;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: SizedBox(
      width: double.infinity,
      child: PencilButton(
        label: label,
        maxLines: 3,
        glyph: glyph,
        primary: primary,
        index: index,
        onPressed: onPressed,
      ),
    ),
  );
}
