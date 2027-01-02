// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:mukihylly/data/camera_gateway.dart';
import 'package:mukihylly/logic/camera_frame.dart';

/// A camera that never touches a plugin. It counts opens and disposes, and can
/// fail on open or on the shot.
class FakeCameraGateway implements CameraGateway {
  FakeCameraGateway({
    this.openFailure,
    this.shotFailure,
    this.photoPath = '/tmp/fake-shot.jpg',
    this.maxZoom = 1,
  });

  /// Every zoom the screen asked for.
  final List<double> zooms = [];

  @override
  double zoom = 1;

  @override
  double maxZoom;

  @override
  Future<void> setZoom(double level) async {
    zooms.add(level);
    zoom = level.clamp(1, maxZoom);
  }

  /// If set, [open] throws it.
  CameraGatewayException? openFailure;

  /// If set, [takePicture] throws it.
  CameraGatewayException? shotFailure;

  final String photoPath;

  int opens = 0;
  int frameStarts = 0;
  int frameStops = 0;

  /// How many of the next [startFrames] calls throw.
  int failStarts = 0;

  /// True while the live stream runs.
  bool get streaming => _onFrame != null;
  void Function(CameraFrame)? _onFrame;

  /// Sends [frame] to the screen as the camera would, if the stream runs.
  void emit(CameraFrame frame) => _onFrame?.call(frame);
  int disposes = 0;
  int shots = 0;
  bool isOpen = false;

  @override
  Future<void> open() async {
    opens++;
    final failure = openFailure;
    if (failure != null) throw failure;
    isOpen = true;
  }

  @override
  double get previewAspect => 0.75;

  /// How often the screen told the camera that it may have turned.
  int turns = 0;

  @override
  Future<void> screenTurned() async => turns++;

  @override
  Listenable? get turned => null;

  @override
  Widget buildPreview() =>
      const ColoredBox(key: ValueKey('fake-preview'), color: Colors.blueGrey);

  @override
  Future<String> takePicture() async {
    shots++;
    final failure = shotFailure;
    if (failure != null) throw failure;
    return photoPath;
  }

  @override
  Future<void> startFrames(void Function(CameraFrame frame) onFrame) async {
    frameStarts++;
    if (failStarts > 0) {
      failStarts--;
      throw StateError('the stream would not start');
    }
    _onFrame = onFrame;
  }

  @override
  Future<void> stopFrames() async {
    frameStops++;
    _onFrame = null;
  }

  @override
  Future<void> dispose() async {
    disposes++;
    _onFrame = null;
    isOpen = false;
  }
}
