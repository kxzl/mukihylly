import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Kotlin side has no tests of its own, so this reads the source: asking
/// for the permission must not touch the folder. A listing that fails (Drive
/// offline) would read as "folder lost, pick it again".
void main() {
  test('stillAllowed asks for the permission and lists nothing', () {
    final source = File(
      'android/app/src/main/kotlin/no/slob/mukihylly/FolderCopy.kt',
    ).readAsStringSync();
    final start = source.indexOf('private fun stillAllowed(');
    final body = source.substring(
      start,
      source.indexOf('private fun', start + 1),
    );

    expect(body, contains('persistedUriPermissions'));
    expect(body, isNot(contains('children(')));
    expect(body, isNot(contains('query(')));
  });

  String source(String file) =>
      File('android/app/src/main/kotlin/no/slob/mukihylly/$file.kt')
          .readAsStringSync();

  /// One function of `FolderCopy.kt`, up to the next.
  String function(String name) {
    final kotlin = source('FolderCopy');
    final start = kotlin.indexOf('private fun $name(');
    expect(start, isNot(-1), reason: name);
    final end = kotlin.indexOf('private fun', start + 1);
    return kotlin.substring(start, end == -1 ? kotlin.length : end);
  }

  test('a chosen copy is kept before it is written over, and put back', () {
    final body = function('writeChosen');
    final failed = body.substring(body.indexOf('catch (e: Throwable)'));

    // The source is opened first: when it is gone, the target is untouched.
    // The old content is kept before the target is opened, which empties it.
    expect(body.indexOf('file ->'), lessThan(body.indexOf('keep(document')));
    expect(
      body.indexOf('keep(document'),
      lessThan(body.indexOf('openOutputStream(')),
    );
    // A size of 0 is a hint: reading must say empty too.
    expect(body, contains('if (size == 0L) runCatching { isEmpty(document) }'));
    expect(body, contains('if (!empty && readsEmpty != null)'));
    // Held open: Android may empty the cache while the phone is full.
    expect(body, contains('old = spare.inputStream()'));
    // It is put back only where the target may have been touched, and only a
    // document that was empty is removed.
    expect(
      failed,
      contains(
        'if ((opened || isEmpty(document)) && !putBack(before, document)) '
        'left = Saved.DAMAGED',
      ),
    );
    expect(
      failed,
      contains(
        'else if (empty || (size == null && !opened && isEmpty(document)))',
      ),
    );
    expect('deleteDocument('.allMatches(body), hasLength(1));
    expect(body, contains('spare.delete()'));
    expect(body, contains('sync(out)'));
    // Which file to write outlives the activity.
    expect(
      source('FolderCopy'),
      contains('state.putString(STATE_SAVE_PATH, savePath)'),
    );
    expect(
      source('FolderCopy'),
      contains('synchronized(writing) { writeChosen(document, path) }'),
    );
  });

  test('the automatic copy is stored before the old one is removed', () {
    final body = function('write');
    final stored = body.indexOf('sync(out)');
    expect(stored, isNot(-1));
    expect(
      stored,
      lessThan(body.indexOf('catch (e: Throwable)')),
      reason: 'a failed sync is a failed write',
    );
    expect(stored, lessThan(body.indexOf('deleteNamed(tree, old, name)')));
  });

  test('putting the old content back is tried twice and never removes', () {
    final body = function('putBack');
    expect(body, contains('repeat(2)'));
    expect(body, contains('old.channel.position(0)'));
    expect(body, contains('sync(out)'));
    expect(body, isNot(contains('deleteDocument(')));
  });

  test('the kept content is complete and stored', () {
    final body = function('keep');
    expect(body, contains('sync(out)'));
    expect(body, contains('source.checkError()'));
    expect(body, contains('check(size == null || count >= size)'));
    expect(body, contains('check(into.length() == count)'));
  });

  test('a sync error fails the write, unless the target has no sync', () {
    final body = function('sync');
    expect(body, contains('Os.fsync(file)'));
    expect(body, contains('if (e.errno !in NO_SYNC) throw e'));
  });

  test('a photo is fetched as a copy is, and never taken for one', () {
    final kotlin = source('FolderCopy');
    expect(
      kotlin,
      contains('"openPhoto" -> open("image/*", REQUEST_PHOTO, result)'),
    );
    // With nobody waiting for it, it is not kept for the next start, which
    // would ask to bring it back.
    expect(
      kotlin,
      contains('REQUEST_PHOTO -> result?.success(uri?.toString())'),
    );
    // Off the main thread, in pieces.
    final body = function('fetch');
    expect(
      body.indexOf('thread {'),
      lessThan(body.indexOf('openAssetFileDescriptor(')),
    );
    expect(body, contains('call.argument<String>("name") ?: "copy.mkh"'));
  });

  test('no space left while a copy is fetched is told as "full"', () {
    expect(function('noSpace'), contains('OsConstants.ENOSPC'));
    expect(
      function('fetch'),
      contains('code = if (noSpace(e)) "full" else "failed"'),
    );
  });

  test('decoding a picture cannot hold up the saving of photos', () {
    final activity = source('MainActivity');
    expect(activity, contains('PictureDecoder(pictureWorker)'));
    expect(
      activity.substring(activity.indexOf('fun onDestroy(')),
      contains('pictureWorker.shutdown()'),
    );
  });

  test('left-over kept content is removed when the app starts', () {
    final activity = source('MainActivity');
    final start = activity.indexOf('fun onCreate(');
    final body = activity.substring(start, activity.indexOf('}', start));
    expect(body, contains('folderCopy.sweepSpares()'));
  });
}
