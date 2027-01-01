import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../logic/camera_frame.dart';
import '../logic/png_encoder.dart';
import '../logic/rgba_image.dart';
import 'camera_gateway.dart';
import 'photo_decode.dart';

/// A camera made of picture files, for trying the live scan on an emulator
/// that has no mug to point at. DEBUG ONLY: started with
/// `--dart-define=FRAMES=fake` in a debug build (see `main.dart`), never part
/// of a release.
///
/// Each file in [folder] is put on a plain white portrait frame, inside the
/// mug outline, and streamed as camera frames for [showFor], then an empty
/// frame for [gapFor], then the next file, round and round. The preview shows
/// the same frame. The manual shutter takes the frame on show.
class FakeFramesGateway implements CameraGateway {
  FakeFramesGateway(
    this.folder, {
    this.showFor = const Duration(seconds: 3),
    this.gapFor = const Duration(milliseconds: 1500),
    this.every = const Duration(milliseconds: 100),
  });

  final Directory folder;
  final Duration showFor;
  final Duration gapFor;

  /// The time between two frames.
  final Duration every;

  /// The frame size: a 9:16 phone picture.
  static const int frameWidth = 540;
  static const int frameHeight = 960;

  /// Where the mug goes on the frame, as shares: the centre of the outline of
  /// the scan screen, and the mug's width.
  static const double _centreY = 0.418;
  static const double _mugWidth = 0.56;

  final List<RgbaImage> _frames = [];
  final ValueNotifier<ui.Image?> _shown = ValueNotifier(null);
  final Stopwatch _clock = Stopwatch();
  Timer? _timer;
  void Function(CameraFrame)? _onFrame;
  RgbaImage? _current;
  int _shownIndex = -2;

  @override
  Future<void> open() async {
    if (_frames.isEmpty) {
      final files =
          folder
              .listSync()
              .whereType<File>()
              .where(
                (f) => RegExp(
                  r'\.(png|jpe?g|webp)$',
                  caseSensitive: false,
                ).hasMatch(f.path),
              )
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      if (files.isEmpty) {
        throw CameraGatewayException(
          CameraFailure.error,
          'no pictures in ${folder.path}',
        );
      }
      for (final f in files) {
        final image = await decodeScaled(f, maxSide: 800);
        try {
          _frames.add(_compose(await toRgba(image)));
        } finally {
          image.dispose();
        }
      }
      _frames.add(_blank());
    }
    _clock
      ..reset()
      ..start();
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => _tick());
    await _show(_frames.length - 1);
  }

  /// The pictures of one cycle: every file, then (after each) the gap.
  int get _cycleMs => showFor.inMilliseconds + gapFor.inMilliseconds;

  void _tick() {
    final ms = _clock.elapsedMilliseconds;
    final photos = _frames.length - 1;
    final slot = (ms ~/ _cycleMs) % photos;
    final onShow = ms % _cycleMs < showFor.inMilliseconds;
    final index = onShow ? slot : photos;
    final frame = _frames[index];
    _current = frame;
    unawaited(_show(index));
    _onFrame?.call(CameraFrame.rgba(frame, atMs: ms));
  }

  Future<void> _show(int index) async {
    if (index == _shownIndex) return;
    _shownIndex = index;
    final frame = _frames[index];
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      frame.pixels,
      frame.width,
      frame.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    final image = await completer.future;
    if (_shownIndex != index) {
      image.dispose();
      return;
    }
    // The old picture is left to the garbage collector: the preview may still
    // be painting it.
    _shown.value = image;
  }

  RgbaImage _blank() {
    final px = RgbaImage.blank(frameWidth, frameHeight);
    px.pixels.fillRange(0, px.pixels.length, 255);
    return px;
  }

  /// [photo] (any size, maybe with transparent pixels) on a white frame, scaled
  /// to [_mugWidth] of its width, centred on the outline.
  RgbaImage _compose(RgbaImage photo) {
    final canvas = _blank();
    final w = (frameWidth * _mugWidth).round();
    final h = (w * photo.height / photo.width).round();
    final left = (frameWidth - w) ~/ 2 - 11;
    final top = (frameHeight * _centreY - h / 2).round();
    for (var y = 0; y < h; y++) {
      final cy = top + y;
      if (cy < 0 || cy >= frameHeight) continue;
      final sy = (y * photo.height / h).floor().clamp(0, photo.height - 1);
      for (var x = 0; x < w; x++) {
        final sx = (x * photo.width / w).floor().clamp(0, photo.width - 1);
        final i = (sy * photo.width + sx) * 4;
        final a = photo.pixels[i + 3];
        final o = (cy * frameWidth + left + x) * 4;
        for (var c = 0; c < 3; c++) {
          canvas.pixels[o + c] =
              (photo.pixels[i + c] * a + 255 * (255 - a)) ~/ 255;
        }
      }
    }
    return canvas;
  }

  @override
  double get previewAspect => frameWidth / frameHeight;

  @override
  Future<void> screenTurned() async {}

  @override
  Listenable? get turned => null;

  @override
  double get zoom => 1;

  @override
  double get maxZoom => 1;

  @override
  Future<void> setZoom(double zoom) async {}

  @override
  Widget buildPreview() => ValueListenableBuilder<ui.Image?>(
    valueListenable: _shown,
    builder: (context, image, _) => image == null
        ? const SizedBox.expand()
        : RawImage(image: image, fit: BoxFit.fill),
  );

  @override
  Future<String> takePicture() async {
    final frame = _current ?? _frames.last;
    final dir = await Directory.systemTemp.createTemp('fake-shot');
    final file = File('${dir.path}/shot.png');
    await file.writeAsBytes(encodePng(frame));
    return file.path;
  }

  @override
  Future<void> startFrames(void Function(CameraFrame frame) onFrame) async {
    _onFrame = onFrame;
  }

  @override
  Future<void> stopFrames() async {
    _onFrame = null;
  }

  @override
  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    _onFrame = null;
    _shownIndex = -2;
    _clock.stop();
  }
}
