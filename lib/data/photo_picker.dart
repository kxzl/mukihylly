import 'dart:io';

import 'package:file_selector/file_selector.dart';

/// Opens the system picker for one photo from the gallery and returns the
/// file, or null if the user cancels. The file is the user's own or a copy in
/// the cache: the caller never deletes it, but says when it is done with it
/// (`deletePickedCopy`, which touches only the copy).
Future<File?> pickGalleryPhoto() async {
  const images = XTypeGroup(
    label: 'images',
    extensions: ['jpg', 'jpeg', 'png', 'webp', 'heic'],
    mimeTypes: ['image/*'],
    uniformTypeIdentifiers: ['public.image'],
  );
  final picked = await openFile(acceptedTypeGroups: [images]);
  return picked == null ? null : File(picked.path);
}
