import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_theme.dart';

// "Share my picture": the user's own photo of a mug, drawn anew on a square of
// paper and handed to the phone's share sheet. Only pixels go into the new
// file, so it carries nothing else: no place, time, phone model, note or value,
// and its name says nothing. The picture is the only thing sent, with no text.

/// The folder in the app's cache that holds the picture being shared.
const String sharePictureFolder = 'share_picture';

/// The name the other app sees.
const String sharePictureName = 'my-mug.png';

const double _canvas = 800;

/// The longer side of a cut-out, which has its own paper margin.
const double _cutoutSide = 640;

/// The longer side of a photo with no cut-out.
const double _photoSide = 720;

/// An 800 px square PNG, not transparent: [photo] (the stored file of the
/// user's own photo) in the middle of the paper of the light look.
Future<Uint8List> sharePicturePng(
  Uint8List photo, {
  required bool cutout,
}) async {
  final codec = await ui.instantiateImageCodec(photo);
  final ui.Image image;
  try {
    image = (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
  final width = image.width.toDouble();
  final height = image.height.toDouble();
  final scale = (cutout ? _cutoutSide : _photoSide) / math.max(width, height);
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawColor(AppColors.light.paper, ui.BlendMode.src)
    ..drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, width, height),
      ui.Rect.fromCenter(
        center: const ui.Offset(_canvas / 2, _canvas / 2),
        width: width * scale,
        height: height * scale,
      ),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final picture = recorder.endRecording();
  try {
    final square = await picture.toImage(_canvas.toInt(), _canvas.toInt());
    try {
      final data = await square.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      square.dispose();
    }
  } finally {
    picture.dispose();
    image.dispose();
  }
}

/// Hands a picture made from [photo] to the system share sheet. [origin] is
/// where the sheet points on an iPad. Throws when the picture cannot be made,
/// written (a full phone) or handed over; a closed sheet is no error.
///
/// The file stays until the next share or start: the other app may read it
/// after the sheet has closed. (On Android share_plus hands over a copy of its
/// own, which it clears at the next share.)
Future<void> shareMyPicture(
  Uint8List photo, {
  required bool cutout,
  ui.Rect? origin,
  Directory? cache,
  Future<Object?> Function(ShareParams params)? share,
}) async {
  final png = await sharePicturePng(photo, cutout: cutout);
  cache ??= await getTemporaryDirectory();
  final file = File('${cache.path}/$sharePictureFolder/$sharePictureName');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(png, flush: true);
  await (share ?? SharePlus.instance.share)(
    ShareParams(
      files: [XFile(file.path, mimeType: 'image/png')],
      sharePositionOrigin: origin,
    ),
  );
}

/// Removes the picture an earlier run shared. Call it at the start. Never
/// throws.
Future<void> sweepSharePicture({Directory? cache}) async {
  try {
    cache ??= await getTemporaryDirectory();
    await Directory('${cache.path}/$sharePictureFolder')
        .delete(recursive: true);
  } catch (_) {
    // Nothing to sweep, or the next start tries again.
  }
}
