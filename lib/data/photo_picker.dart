import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../strings.dart';
import 'folder_copy.dart';

/// Opens the system picker for one photo from the gallery and returns the
/// file, or null if the user cancels. The file is the user's own or a copy in
/// the cache: the caller never deletes it, but says when it is done with it
/// (`deletePickedCopy`, which touches only the copy).
///
/// On Android through `FolderCopy.kt`: the plugin reads the whole photo on the
/// main thread, so the app froze while a cloud folder sent it. Throws a
/// [PhotoFetchFailed] when the photo does not come ([photoPickProblem] has the
/// words).
Future<File?> pickGalleryPhoto() async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    const channel = ChannelFolderCopy.defaultChannel;
    final uri = await channel.invokeMethod<String>('openPhoto');
    if (uri == null) return null;
    fetchingPhoto.value = ++_fetches > 0;
    try {
      final path = await channel.invokeMethod<String>('copyIn', {
        'uri': uri,
        'name': 'photo',
      });
      return File(path!);
    } catch (e) {
      throw PhotoFetchFailed(
        phoneFull: e is PlatformException && e.code == 'full',
        cause: e,
      );
    } finally {
      fetchingPhoto.value = --_fetches > 0;
    }
  }
  const images = XTypeGroup(
    label: 'images',
    extensions: ['jpg', 'jpeg', 'png', 'webp', 'heic'],
    mimeTypes: ['image/*'],
    uniformTypeIdentifiers: ['public.image'],
  );
  final picked = await openFile(acceptedTypeGroups: [images]);
  return picked == null ? null : File(picked.path);
}

/// True while a chosen photo is fetched; from a cloud folder that can be slow.
final ValueNotifier<bool> fetchingPhoto = ValueNotifier(false);

/// How many run: a page that was left lets its own go on.
int _fetches = 0;

/// The photo was chosen but could not be fetched.
class PhotoFetchFailed implements Exception {
  const PhotoFetchFailed({this.phoneFull = false, this.cause});

  /// There is no room for it on the phone.
  final bool phoneFull;

  /// For logs only.
  final Object? cause;

  @override
  String toString() => 'PhotoFetchFailed(phoneFull: $phoneFull, $cause)';
}

/// What to tell the user when [pickGalleryPhoto] threw [error].
String photoPickProblem(Object error) => switch (error) {
  PhotoFetchFailed(phoneFull: true) => Strings.phoneFull,
  PhotoFetchFailed() => Strings.photoStalled,
  _ => Strings.scanGalleryFailed,
};
