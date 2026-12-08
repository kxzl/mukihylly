// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:mukihylly/data/camera_gateway.dart';

/// A camera that never touches a plugin. It counts opens and disposes, and can
/// fail on open or on the shot.
class FakeCameraGateway implements CameraGateway {
  FakeCameraGateway({
    this.openFailure,
    this.shotFailure,
    this.photoPath = '/tmp/fake-shot.jpg',
  });

  /// If set, [open] throws it.
  CameraGatewayException? openFailure;

  /// If set, [takePicture] throws it.
  CameraGatewayException? shotFailure;

  final String photoPath;

  int opens = 0;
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
  Future<void> dispose() async {
    disposes++;
    isOpen = false;
  }
}
