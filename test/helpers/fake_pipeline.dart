import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:mukihylly/data/photo_pipeline.dart';
import 'package:mukihylly/logic/camera_frame.dart';
import 'package:mukihylly/logic/mask_check.dart';
import 'package:mukihylly/logic/png_encoder.dart';
import 'package:mukihylly/logic/rgba_image.dart';

import 'fake_segmenter.dart';

/// A small valid PNG, for tests that only need some picture bytes.
Uint8List tinyPng({int width = 8, int height = 8}) {
  final image = RgbaImage.blank(width, height);
  for (var i = 0; i < image.pixels.length; i += 4) {
    image.pixels.setRange(i, i + 4, const [200, 80, 60, 255]);
  }
  return encodePng(image);
}

/// A pipeline that answers at once with [result], with no isolate, so a widget
/// test needs no real async. [useAsItIs] returns [asItIs].
class FakePipeline extends PhotoPipeline {
  FakePipeline({
    PhotoResult? result,
    Uint8List? asItIs,
    FakeSegmenter? segmenter,
  }) : result = result ?? PhotoReady(tinyPng()),
       asItIs = asItIs ?? tinyPng(width: 16, height: 16),
       fakeSegmenter = segmenter ?? FakeSegmenter.unavailable(),
       super(segmenter ?? FakeSegmenter.unavailable());

  PhotoResult result;

  /// When set, `makeStandard` waits for it (a slow cut).
  Completer<void>? hold;
  final Uint8List asItIs;
  final FakeSegmenter fakeSegmenter;

  int made = 0;

  /// The seed name the last `makeStandard` call got (the mug id).
  String? lastSeed;
  int asIsCalls = 0;

  /// How often the screen asked to stop a running bake.
  int bakeCancels = 0;

  @override
  void cancelBake() => bakeCancels++;

  @override
  Future<PhotoResult> makeStandard(
    File photo, {
    required String seedName,
  }) async {
    made++;
    lastSeed = seedName;
    await hold?.future;
    return result;
  }

  /// How many cut-outs the live scan asked to bake.
  int baked = 0;

  /// The seed name the last `bakeCutout` call got.
  String? lastBakeSeed;

  /// The cut-out the last `bakeCutout` call got.
  RgbaImage? lastBakeInput;

  /// How long `bakeCutout` takes, when a test needs it slow.
  Duration bakeDelay = Duration.zero;

  @override
  Future<PhotoResult> bakeCutout(
    RgbaImage cutout, {
    required String seedName,
  }) async {
    baked++;
    lastBakeSeed = seedName;
    lastBakeInput = cutout;
    if (bakeDelay > Duration.zero) await Future<void>.delayed(bakeDelay);
    return result;
  }

  /// The squares made of photos without a cut-out: true for a shot (under the
  /// outline), false for a gallery photo (the middle).
  final List<bool> squares = [];

  /// What [squareCrop] gives: opaque.
  final Uint8List square = tinyPng(width: 12, height: 12);

  @override
  Future<Uint8List> squareCrop(
    File photo, {
    FrameRegion Function(double aspect)? region,
  }) async {
    squares.add(region != null);
    return square;
  }

  /// The live squares made into a photo.
  final List<RgbaImage> livePhotos = [];

  @override
  Future<Uint8List> squarePng(RgbaImage square) async {
    livePhotos.add(square);
    return this.square;
  }

  @override
  Future<Uint8List> useAsItIs(File photo) async {
    asIsCalls++;
    return asItIs;
  }

  static PhotoResult refused() => const PhotoRefused(MaskVerdict.tooSmall);
}
