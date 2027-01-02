import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../logic/normalize_photo.dart';
import '../logic/png_encoder.dart';
import '../logic/rgba_image.dart';
import '../theme/app_theme.dart';
import 'photo_decode.dart';

// "Share my photo": the user's own photo of a mug, drawn anew on a square of
// paper and handed to the phone's share sheet. Only pixels go into the new
// file, so it carries nothing else: no place, time, phone model, note or value,
// and its name says nothing. The picture is the only thing sent, with no text.

/// The folder in the app's cache that holds the picture being shared.
const String sharePictureFolder = 'share_picture';

/// The name the other app sees.
const String sharePictureName = 'my-mug.png';

const int _canvas = 800;

/// The longer side of a cut-out, which has its own paper margin.
const int _cutoutSide = 640;

/// The longer side of a photo with no cut-out.
const int _photoSide = 720;

/// An 800 px square PNG, not transparent: [photo] (the stored file of the
/// user's own photo) in the middle of the paper of the light look. Any size of
/// photo will do. The phone decodes it (see `photo_decode.dart`) and the rest
/// is plain Dart in a background isolate, so on Android 9 and newer no picture
/// is read back from the graphics chip.
Future<Uint8List> sharePicturePng(
  Uint8List photo, {
  required bool cutout,
}) async {
  final pixels = await decodeToRgba(photo);
  return _compose(pixels, cutout ? _cutoutSide : _photoSide);
}

// Apart, so the isolate is handed these two values and nothing else.
Future<Uint8List> _compose(RgbaImage photo, int longSide) {
  final paper = (
    (lightPaper.r * 255).round(),
    (lightPaper.g * 255).round(),
    (lightPaper.b * 255).round(),
  );
  return Isolate.run(
    () => encodePng(
      onPaper(photo, size: _canvas, longSide: longSide, paper: paper),
    ),
  );
}

/// Hands a picture made from [photo] to the system share sheet. [origin] is
/// where the sheet points on an iPad. [wanted] is asked once the picture is
/// drawn and written: false and no sheet opens. Throws when the picture cannot be made,
/// written (a full phone) or handed over; a closed sheet is no error.
///
/// The file stays after the sheet has closed, for the other app to read, until
/// the next share or start. On Android share_plus hands over a copy of its own,
/// `<cache>/share_plus/my-mug.png`. That one stays, also after the photo is
/// removed, until share_plus shares something again or [sweepSharePicture]
/// finds it more than a day old.
Future<void> shareMyPicture(
  Uint8List photo, {
  required bool cutout,
  ui.Rect? origin,
  bool Function()? wanted,
  Directory? cache,
  Future<Object?> Function(ShareParams params)? share,
}) async {
  final png = await sharePicturePng(photo, cutout: cutout);
  cache ??= await getTemporaryDirectory();
  final file = File('${cache.path}/$sharePictureFolder/$sharePictureName');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(png, flush: true);
  if (wanted != null && !wanted()) return;
  await (share ?? SharePlus.instance.share)(
    ShareParams(
      files: [XFile(file.path, mimeType: 'image/png')],
      sharePositionOrigin: origin,
    ),
  );
}

/// How long share_plus's copy is left for a slow receiver.
const Duration _receiverTime = Duration(days: 1);

/// Removes the picture an earlier run shared: our own file, and share_plus's
/// copy of it once that is more than a day old. Only that one file of
/// share_plus, never its folder. Call it at the start. Never throws.
Future<void> sweepSharePicture({Directory? cache}) async {
  try {
    cache ??= await getTemporaryDirectory();
  } catch (_) {
    return;
  }
  try {
    await Directory('${cache.path}/$sharePictureFolder')
        .delete(recursive: true);
  } catch (_) {
    // Nothing to sweep, or the next start tries again.
  }
  try {
    final copy = File('${cache.path}/share_plus/$sharePictureName');
    final age = DateTime.now().difference(await copy.lastModified());
    if (age > _receiverTime) await copy.delete();
  } catch (_) {
    // No copy, or the next start tries again.
  }
}
