import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mukihylly/data/download_failure.dart';

void main() {
  test('says what the user can do about it', () {
    expect(
      downloadFailureOf(
        const FileSystemException('x', 'f', OSError('full', 28)),
      ),
      DownloadFailure.noSpace,
    );
    for (final offline in <Object>[
      const SocketException('no route'),
      TimeoutException('slow'),
      http.ClientException('Connection closed'),
    ]) {
      expect(downloadFailureOf(offline), DownloadFailure.offline);
    }
    for (final other in <Object>[
      http.ClientException('HTTP 500'),
      const FormatException('File hash does not match'),
      const FileSystemException('x', 'f', OSError('denied', 13)),
    ]) {
      expect(downloadFailureOf(other), DownloadFailure.other);
    }
  });
}
