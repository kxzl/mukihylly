import 'dart:io';

import 'package:file_selector/file_selector.dart';

/// Opens the system picker for one photo from the gallery and returns the
/// file, or null if the user cancels. The file is the user's own or a copy in
/// the cache: the caller never deletes it.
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
