import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Why a download failed, as far as the user can do something about it.
enum DownloadFailure {
  /// No connection, or it broke off.
  offline,

  /// The phone has no room for the file.
  noSpace,

  /// Anything else: the server, or a file that does not check out.
  other,
}

/// The errno of "no space left" and "quota exceeded" on Android, iOS and macOS.
const Set<int> _noSpaceCodes = {28, 69, 122};

/// What [error], thrown while downloading, means for the user.
DownloadFailure downloadFailureOf(Object error) {
  if (error is FileSystemException) {
    return _noSpaceCodes.contains(error.osError?.errorCode)
        ? DownloadFailure.noSpace
        : DownloadFailure.other;
  }
  // The repositories throw 'HTTP <status>' when the server answered.
  if (error is http.ClientException) {
    return error.message.startsWith('HTTP ')
        ? DownloadFailure.other
        : DownloadFailure.offline;
  }
  if (error is SocketException ||
      error is TimeoutException ||
      error is TlsException ||
      error is HttpException) {
    return DownloadFailure.offline;
  }
  return DownloadFailure.other;
}
