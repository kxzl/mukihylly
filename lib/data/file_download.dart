import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../models/manifest.dart';
import 'download_failure.dart';

/// Stops a download on purpose; not an error for the user.
class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// Fetches the file [entry] names from [uri] and returns it once its size and
/// SHA-256 are right. The caller moves it to [path].
///
/// Until then it grows in a part file next to [path], named after the SHA-256,
/// so a download that broke off, also by closing the app, goes on where it
/// stopped, and a part of another version is dropped. The part is deleted when
/// the user cancels, the phone is full or the content is wrong. A wrong file
/// that was built on an earlier part is fetched once more from the start.
///
/// [onBytes] gets the bytes of this file that are on the phone so far.
Future<File> downloadFile({
  required http.Client client,
  required Uri uri,
  required ManifestFile entry,
  required String path,
  required Duration connectTimeout,
  required Duration chunkTimeout,
  required bool Function() cancelled,
  required void Function(int) onBytes,
}) async {
  final part = File('$path.${entry.sha256.substring(0, 16)}.partial');
  await _dropOtherParts(path, part);
  final expected = entry.bytes;
  var retried = false;
  while (true) {
    var have = await part.exists() ? await part.length() : 0;
    if (expected != null && have > expected) {
      await part.delete();
      have = 0;
    }
    try {
      if (cancelled()) throw const DownloadCancelled();
      if (have > 0) onBytes(have);
      if (have == 0 || expected == null || have < expected) {
        await _append(
          client,
          uri,
          part,
          have: have,
          expected: expected,
          connectTimeout: connectTimeout,
          chunkTimeout: chunkTimeout,
          cancelled: cancelled,
          onBytes: onBytes,
        );
      }
      final digest = await sha256.bind(part.openRead()).first;
      if (cancelled()) throw const DownloadCancelled();
      if (digest.toString() != entry.sha256) {
        throw const FormatException('File hash does not match');
      }
      return part;
    } catch (e) {
      final wrong = e is FormatException;
      if (wrong ||
          cancelled() ||
          downloadFailureOf(e) == DownloadFailure.noSpace) {
        try {
          if (await part.exists()) await part.delete();
        } catch (_) {
          // The next download checks it again.
        }
      }
      if (!wrong || have == 0 || retried || cancelled()) rethrow;
      retried = true;
    }
  }
}

/// One request: asks for what is missing after the first [have] bytes of
/// [part] and writes it there. A server that sends the whole file instead
/// replaces the part, but only with a file of the right size or with one that
/// broke off further on: a Wi-Fi sign-in page answers 200 too.
Future<void> _append(
  http.Client client,
  Uri uri,
  File part, {
  required int have,
  required int? expected,
  required Duration connectTimeout,
  required Duration chunkTimeout,
  required bool Function() cancelled,
  required void Function(int) onBytes,
}) async {
  // A compressed answer would make the byte positions mean something else.
  final request = http.Request('GET', uri)
    ..headers['Accept-Encoding'] = 'identity';
  if (have > 0) request.headers['Range'] = 'bytes=$have-';
  final response = await client.send(request).timeout(connectTimeout);
  final status = response.statusCode;
  // Nothing left to send: the hash tells whether the part is the file.
  if (status == 416 && have > 0) return;
  // Another size than the manifest names: not the file, so the part stays.
  final length = response.contentLength;
  if (status == 200 &&
      have > 0 &&
      expected != null &&
      length != null &&
      length != expected) {
    throw http.ClientException('Not the file', uri);
  }
  var received = have;
  if (status == 206 && have > 0) {
    final range = response.headers['content-range'] ?? '';
    if (!range.startsWith('bytes $have-') ||
        (expected != null && !range.endsWith('/$expected'))) {
      throw const FormatException('The server sent another piece');
    }
  } else if (status == 200) {
    received = 0;
  } else {
    throw http.ClientException('HTTP $status', uri);
  }
  final start = received;
  // A whole file that comes while a part waits is written beside it first: with
  // no size named, only its end tells whether it is the file. The name makes
  // [_dropOtherParts] remove one that the app's closing left behind.
  final aside = start == 0 && have > 0 && expected != null;
  final target = aside
      ? File(part.path.replaceFirst(RegExp(r'\.partial$'), '.new.partial'))
      : part;
  var keep = false;
  final sink = target.openWrite(
    mode: start == 0 ? FileMode.write : FileMode.append,
  );
  try {
    await for (final chunk in response.stream.timeout(chunkTimeout)) {
      if (cancelled()) throw const DownloadCancelled();
      received += chunk.length;
      if (expected != null && received > expected) {
        if (aside) throw http.ClientException('Not the file', uri);
        throw const FormatException('File is larger than the manifest says');
      }
      sink.add(chunk);
      await sink.flush();
      onBytes(received);
    }
    await sink.close();
    keep = received == expected;
  } catch (e) {
    try {
      await sink.close();
    } catch (_) {
      // The download already failed; this is the error that counts.
    }
    // It broke off further on than the part reaches: go on from there.
    keep = received > have && received <= (expected ?? received);
    rethrow;
  } finally {
    if (aside) await _settle(target, part, keep: keep);
  }
  if (expected != null && received < expected) {
    // The server's whole answer arrived and it is still short: another file.
    if (!aside && received - start == length) {
      throw const FormatException('File is shorter than the manifest says');
    }
    throw http.ClientException('The download broke off', uri);
  }
}

/// Moves [aside] over [part], or deletes it. Never throws.
Future<void> _settle(File aside, File part, {required bool keep}) async {
  try {
    if (keep) {
      await aside.rename(part.path);
    } else if (await aside.exists()) {
      await aside.delete();
    }
  } catch (_) {
    // The next download drops it.
  }
}

/// Deletes the parts of other versions of the file at [path]. Never throws.
Future<void> _dropOtherParts(String path, File keep) async {
  try {
    await for (final item in keep.parent.list()) {
      if (item is File &&
          item.path != keep.path &&
          item.path.startsWith('$path.') &&
          item.path.endsWith('.partial')) {
        await item.delete();
      }
    }
  } catch (_) {
    // Next download tries again.
  }
}
