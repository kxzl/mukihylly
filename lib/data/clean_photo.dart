import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../logic/jpeg_check.dart';

/// Makes the copy of a photo that the user sends to us: a new JPEG from the
/// pixels alone (`CleanPhoto.kt`), upright, sRGB, on white, with its markers
/// checked. Whatever is not surely clean is refused; the original is never a
/// fallback, and is never changed or deleted here.

/// Whether this phone can make the copy. A seam for tests.
@visibleForTesting
bool nativeCleaning = Platform.isAndroid;

const MethodChannel _channel = MethodChannel('no.slob.mukihylly/clean_photo');

/// The folder in the cache. Each copy has a folder of its own with a random
/// name in it: nothing there is named after the original.
const String _folder = 'clean_photo';

/// The long side the copy is made with: a little under [photoMaxLongSide], the
/// limit of the check, so a picture of 8160 by 6120 (50 MP) is halved while it
/// is decoded (about 100 MB, not 250).
const int photoCopyLongSide = 4080;

/// Why no copy was made.
enum CleanPhotoProblem {
  /// Not an Android phone.
  unsupported,

  /// The short side is under [photoMinShortSide], as the photo is or after
  /// the long side was brought down to [photoCopyLongSide].
  tooSmall,

  /// The phone could not read the photo or write the copy: not a picture, no
  /// memory, no room.
  unreadable,

  /// The copy is outside the byte limits, even at the lowest quality.
  badSize,

  /// The marker check found something that must not be sent.
  notClean,
}

/// No copy was made, and nothing may be sent.
class CleanPhotoRefused implements Exception {
  const CleanPhotoRefused(this.problem, [this.detail]);

  final CleanPhotoProblem problem;

  /// For logs only. Never a path.
  final String? detail;

  @override
  String toString() => 'CleanPhotoRefused(${problem.name}, $detail)';
}

/// A checked copy in the cache. The caller moves [file] away or [discard]s it.
class CleanPhoto {
  CleanPhoto._(this.file, this.bytes, this.width, this.height);

  final File file;
  final int bytes;
  final int width;
  final int height;

  /// Deletes the copy and its folder; also right after [file] was moved away.
  /// Never throws.
  Future<void> discard() => _delete(file.parent);
}

Future<void> _delete(Directory folder) async {
  try {
    await folder.delete(recursive: true);
  } catch (_) {
    // Gone, or the next start sweeps it.
  }
}

/// Makes the checked copy of [source]. Throws [CleanPhotoRefused], and nothing
/// else; nothing is left in the cache then.
Future<CleanPhoto> cleanPhoto(
  File source, {
  Directory? cache,
  Duration timeout = const Duration(seconds: 60),
}) async {
  if (!nativeCleaning) {
    throw const CleanPhotoRefused(CleanPhotoProblem.unsupported);
  }
  Directory? folder;
  var kept = false;
  try {
    cache ??= await getTemporaryDirectory();
    final random = Random.secure();
    final name = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    folder = await Directory('${cache.path}/$_folder/$name')
        .create(recursive: true);
    final out = File('${folder.path}/photo.jpg');
    await _channel
        .invokeMethod<Object?>('clean', {
          'inPath': source.path,
          'outPath': out.path,
          'maxSide': photoCopyLongSide,
          'minSide': photoMinShortSide,
          'maxBytes': photoMaxBytes,
        })
        .timeout(timeout);
    // The file is what counts, not what the channel said about it.
    final path = out.path;
    final (check, bytes) = await Isolate.run(() => _check(path));
    if (check.fault != null) {
      throw CleanPhotoRefused(
        bytes < photoMinBytes || bytes > photoMaxBytes
            ? CleanPhotoProblem.badSize
            : CleanPhotoProblem.notClean,
        check.fault,
      );
    }
    kept = true;
    return CleanPhoto._(out, bytes, check.width, check.height);
  } on CleanPhotoRefused {
    rethrow;
  } on PlatformException catch (e) {
    throw CleanPhotoRefused(switch (e.code) {
      'too_small' => CleanPhotoProblem.tooSmall,
      'too_large' => CleanPhotoProblem.badSize,
      _ => CleanPhotoProblem.unreadable,
    }, e.code);
  } catch (e) {
    // The type only: the message of a file error holds the path.
    throw CleanPhotoRefused(CleanPhotoProblem.unreadable, '${e.runtimeType}');
  } finally {
    if (!kept && folder != null) await _delete(folder);
  }
}

(JpegCheck, int) _check(String path) {
  final file = File(path);
  final length = file.lengthSync();
  // Not read when it is far too big.
  if (length > photoMaxBytes) {
    return ((fault: 'over the byte limit', width: 0, height: 0), length);
  }
  final bytes = file.readAsBytesSync();
  return (checkCleanJpeg(bytes), bytes.length);
}

/// Removes the copies an earlier run left. Call it at the start, before a photo
/// can be chosen. Never throws.
Future<void> sweepCleanPhotos({Directory? cache}) async {
  try {
    cache ??= await getTemporaryDirectory();
    await _delete(Directory('${cache.path}/$_folder'));
  } catch (_) {
    // No cache folder to sweep.
  }
}
