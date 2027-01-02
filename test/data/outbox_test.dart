import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/data/outbox.dart';
import 'package:mukihylly/data/relay_client.dart';
import 'package:mukihylly/logic/feedback.dart';
import 'package:mukihylly/logic/relay_code.dart';
import 'package:mukihylly/models/drafts.dart';

const content = ReportContent(
  kind: ReportKind.problem,
  text: 'The shelf is empty.',
  email: 'a@b.no',
);

const details = FeedbackDetails(
  version: '0.3.0 (1)',
  phone: 'Maker Model',
  language: 'English',
  textSize: 100,
);

/// The photo a page would show: the one saved last.
PhotoDraft? shown;

/// An outbox whose page shows what it saved.
class _Outbox extends Outbox {
  _Outbox({required super.support, super.relay, super.now});

  @override
  Future<PhotoDraft> savePhoto(File clean, {required String mug}) async =>
      shown = await super.savePhoto(clean, mug: mug);
}

/// A file that cannot be deleted.
class _StuckFile extends Fake implements File {
  _StuckFile(this.path);

  @override
  final String path;

  @override
  Future<File> delete({bool recursive = false}) =>
      Future.error(FileSystemException('stuck', path));

  @override
  Future<bool> exists() async => true;
}

/// A relay that keeps what it has received, as the real one does.
class FakeRelay {
  /// The requests as `METHOD id`.
  final List<String> log = [];
  final List<Map<String, Object?>> posts = [];
  final Set<String> received = {};
  final Set<String> reserved = {};

  /// Answers this instead, while it gives a response.
  FutureOr<http.Response?> Function(http.Request)? override;

  late final http.Client client = MockClient((request) async {
    final json = request.headers['content-type'] == 'application/json'
        ? jsonDecode(request.body) as Map<String, Object?>
        : null;
    if (json != null) posts.add(json);
    final id = (json?['id'] ?? request.headers['x-send-id'])! as String;
    log.add('${request.method} $id');
    final other = await override?.call(request);
    if (other != null) return other;
    final code = relayCode(id);
    if (received.contains(id)) return reply(200, {'ok': true, 'code': code});
    if (request.url.path == '/v1/report') {
      received.add(id);
      return reply(200, {'ok': true, 'code': code});
    }
    if (request.method == 'POST') {
      reserved.add(id);
      return reply(200, {'ok': true, 'upload': true});
    }
    if (!reserved.contains(id)) {
      return reply(404, {'ok': false, 'error': 'unknown'});
    }
    received.add(id);
    return reply(200, {'ok': true, 'code': code});
  });

  static http.Response reply(int status, Map<String, Object?> body) =>
      http.Response(jsonEncode(body), status);
  static http.Response refuse(int status, String error) =>
      reply(status, {'ok': false, 'error': error});
}

void main() {
  late Directory dir;
  late FakeRelay fake;
  late DateTime now;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('outbox');
    addTearDown(() => dir.delete(recursive: true));
    fake = FakeRelay();
    shown = null;
    now = DateTime.utc(2027, 1, 1);
  });

  /// A new one stands for the app after it was killed.
  Outbox outbox({bool sends = true}) => _Outbox(
    support: () async => dir,
    relay: sends
        ? RelayClient(
            base: Uri.parse('https://relay.example'),
            client: fake.client,
          )
        : null,
    now: () => now,
  );

  File at(String name) => File('${dir.path}/outbox/$name');
  Set<String> files() => {
    if (Directory('${dir.path}/outbox').existsSync())
      for (final f in Directory('${dir.path}/outbox').listSync())
        f.uri.pathSegments.last,
  };

  Future<File> picture([int fill = 1, int bytes = 200000]) =>
      File('${dir.path}/clean$fill.jpg').writeAsBytes(List.filled(bytes, fill));

  /// A tap on Send on a page that shows [page], by default the last saved.
  Future<RelayAnswer> send(
    Outbox box, {
    String credit = 'Kim',
    PhotoDraft? page,
  }) => box.sendPhoto(
    shown:
        page ??
        shown ??
        // No photo was ever saved.
        PhotoDraft(
          id: 'none',
          mug: 'alpha',
          sha256: '0' * 64,
          bytes: 1,
          created: now,
        ),
    terms: '2027-1',
    lang: 'nb',
    version: '0.3.0',
    credit: credit,
  );

  RelayProblem? problemOf(RelayAnswer a) =>
      a is RelayNotSent ? a.problem : null;

  /// Makes every file in the outbox two hours old.
  void age() {
    for (final f in Directory('${dir.path}/outbox').listSync()) {
      (f as File).setLastModifiedSync(now.subtract(const Duration(hours: 2)));
    }
  }

  group('report', () {
    test('sent: the code of its id, the details, and no draft left', () async {
      final box = outbox();
      final answer = await box.sendReport(content, details: details);
      final post = fake.posts.single;
      expect((answer as RelaySent).code, relayCode(post['id']! as String));
      expect(post, {
        'id': post['id'],
        'kind': 'problem',
        'text': 'The shelf is empty.',
        'email': 'a@b.no',
        'details': {
          'version': '0.3.0 (1)',
          'phone': 'Maker Model',
          'language': 'English',
          'textSize': '100%',
        },
      });
      expect(await box.report(), isNull);
      // Only the code, until it has been seen.
      expect(files(), {'sent.json'});
    });

    test('without the tick no details go, and no empty e-mail', () async {
      await outbox().sendReport(
        const ReportContent(
          kind: ReportKind.idea,
          text: 'More mugs',
          withDetails: false,
        ),
        details: details,
      );
      expect(fake.posts.single.keys, {'id', 'kind', 'text'});
    });

    test('is saved as typed and read again after a kill', () async {
      await outbox().saveReport(content);
      final draft = (await outbox().report())!;
      expect(draft.content, content);
      expect(fake.log, isEmpty);
      await outbox().saveReport(
        const ReportContent(kind: ReportKind.problem, text: '  '),
      );
      expect(files(), isEmpty);
    });

    test('a retry keeps the id, a change takes a new one', () async {
      fake.override = (_) => FakeRelay.refuse(503, 'later');
      expect(problemOf(await outbox().sendReport(content)), RelayProblem.later);
      await outbox().sendReport(content);
      await outbox().sendReport(
        const ReportContent(
          kind: ReportKind.problem,
          text: 'The shelf is empty!',
          email: 'a@b.no',
        ),
      );
      expect(fake.log[0], fake.log[1]);
      expect(fake.log[2], isNot(fake.log[1]));
    });

    test('a lost answer: the retry gets the same code', () async {
      fake.override = (r) {
        fake.received.add((jsonDecode(r.body) as Map)['id'] as String);
        throw http.ClientException('broke off');
      };
      final lost = await outbox().sendReport(content);
      expect(
        (lost as RelayNotSent).reachedCode,
        relayCode((await outbox().report())!.id),
      );
      fake.override = null;
      final answer = await outbox().sendReport(content);
      expect(answer, isA<RelaySent>());
      expect(fake.received, hasLength(1));
    });

    test('a refused report is not sent again until it changes', () async {
      fake.override = (_) => FakeRelay.refuse(400, 'bad');
      expect(problemOf(await outbox().sendReport(content)), RelayProblem.bad);
      expect(problemOf(await outbox().sendReport(content)), RelayProblem.bad);
      expect(fake.log, hasLength(1));
      expect((await outbox().report())!.content, content);
    });

    test('two taps send once; what is typed meanwhile stays', () async {
      final gate = Completer<void>();
      fake.override = (_) async {
        await gate.future;
        return null;
      };
      final box = outbox();
      final first = box.sendReport(content);
      final second = box.sendReport(content);
      const more = ReportContent(kind: ReportKind.problem, text: 'And more');
      await box.saveReport(more);
      gate.complete();
      expect(await first, isA<RelaySent>());
      expect(await second, isA<RelaySent>());
      expect(fake.log, hasLength(1));
      expect((await box.report())!.content, more);
    });

    test('other text while sending: saved, said no to, not queued', () async {
      final gate = Completer<void>();
      fake.override = (_) async {
        await gate.future;
        return null;
      };
      final box = outbox();
      final first = box.sendReport(content);
      const more = ReportContent(kind: ReportKind.problem, text: 'And more');
      final other = await box
          .sendReport(more)
          .timeout(const Duration(seconds: 5));
      expect(problemOf(other), RelayProblem.later);
      expect((await box.report())!.content, more);
      await box.deleteReport();
      gate.complete();
      expect(await first, isA<RelaySent>());
      await pumpEventQueue();
      expect(fake.log, hasLength(1));
      expect(await box.report(), isNull);
    });

    test('no relay address: kept, nothing requested', () async {
      expect(Outbox.app.relay, isNull);
      final box = outbox(sends: false);
      expect(problemOf(await box.sendReport(content)), RelayProblem.off);
      expect(await box.report(), isNotNull);
      expect(fake.log, isEmpty);
    });
  });

  group('photo', () {
    test('saved with its hash, the given file taken over', () async {
      final clean = await picture();
      final bytes = await clean.readAsBytes();
      final draft = await outbox().savePhoto(clean, mug: 'alpha');
      expect(draft.sha256, crypto.sha256.convert(bytes).toString());
      expect(draft.bytes, bytes.length);
      expect(draft.terms, isEmpty);
      expect(clean.existsSync(), isFalse);
      expect(files(), {'photo.json', draft.fileName});
      expect((await outbox().photo())!.id, draft.id);
    });

    test('sent: reserve, upload, and nothing left', () async {
      final box = outbox();
      final draft = await box.savePhoto(await picture(), mug: 'alpha');
      final answer = await send(box);
      expect((answer as RelaySent).code, relayCode(draft.id));
      expect(fake.log, ['POST ${draft.id}', 'PUT ${draft.id}']);
      expect(fake.posts.single, {
        'id': draft.id,
        'mug': 'alpha',
        'bytes': 200000,
        'sha256': draft.sha256,
        'terms': '2027-1',
        'credit': 'Kim',
        'lang': 'nb',
        'version': '0.3.0',
      });
      expect(files(), isEmpty);
    });

    test('an 8 MB file goes whole', () async {
      final box = outbox();
      await box.savePhoto(await picture(3, 8000000), mug: 'alpha');
      var length = 0;
      fake.override = (r) {
        if (r.method == 'PUT') length = r.bodyBytes.length;
        return null;
      };
      expect(await send(box), isA<RelaySent>());
      expect(length, 8000000);
    });

    test('404 once: reserves again; twice: later', () async {
      var puts = 0;
      fake.override = (r) => r.method == 'PUT' && puts++ == 0
          ? FakeRelay.refuse(404, 'unknown')
          : null;
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      expect(await send(box), isA<RelaySent>());
      expect(fake.log.map((l) => l.split(' ').first), [
        'POST',
        'PUT',
        'POST',
        'PUT',
      ]);

      fake.log.clear();
      fake.override = (r) =>
          r.method == 'PUT' ? FakeRelay.refuse(404, 'unknown') : null;
      await box.savePhoto(await picture(2), mug: 'alpha');
      expect(problemOf(await send(box)), RelayProblem.later);
      expect(fake.log, hasLength(4));
      expect(await box.photo(), isNotNull);
    });

    test('the id stays for a retry and changes with the content', () async {
      fake.override = (_) => FakeRelay.refuse(429, 'full');
      final box = outbox();
      final first = await box.savePhoto(await picture(), mug: 'alpha');
      expect(problemOf(await send(box)), RelayProblem.full);
      await send(outbox());
      expect((await box.photo())!.id, first.id);

      await send(box, credit: 'Alex');
      final named = (await box.photo())!;
      expect(named.id, isNot(first.id));
      await box.sendPhoto(
        shown: shown!,
        terms: '2027-1',
        lang: 'nb',
        version: '0.3.0',
        credit: 'Alex',
        email: 'a@b.no',
      );
      final mailed = (await box.photo())!;
      expect(mailed.id, isNot(named.id));

      // The same picture of the same mug is the same draft.
      expect(
        (await box.savePhoto(await picture(), mug: 'alpha')).id,
        mailed.id,
      );
      final otherMug = await box.savePhoto(await picture(), mug: 'beta');
      expect(otherMug.id, isNot(mailed.id));
      final otherPhoto = await box.savePhoto(await picture(2), mug: 'beta');
      expect(otherPhoto.id, isNot(otherMug.id));
      expect(files(), {'photo.json', otherPhoto.fileName});
    });

    test('a refused picture is not sent again, also with a new name', () async {
      fake.override = (r) =>
          r.method == 'PUT' ? FakeRelay.refuse(422, 'photo') : null;
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      expect(problemOf(await send(box)), RelayProblem.photo);
      expect(problemOf(await send(outbox())), RelayProblem.photo);
      expect(problemOf(await send(box, credit: 'Alex')), RelayProblem.photo);
      expect(fake.log, hasLength(2));
      await box.savePhoto(await picture(2), mug: 'alpha');
      fake.override = null;
      expect(await send(box), isA<RelaySent>());
    });

    test('409 keeps the draft and may be tried again', () async {
      fake.override = (_) => FakeRelay.refuse(409, 'terms');
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      expect(problemOf(await send(box)), RelayProblem.terms);
      expect(problemOf(await send(box)), RelayProblem.terms);
      expect(fake.log, hasLength(2));
    });

    test('killed after the relay had it: no second upload', () async {
      fake.override = (r) {
        if (r.method != 'PUT') return null;
        fake.received.add(r.headers['x-send-id']!);
        throw http.ClientException('broke off');
      };
      await outbox().savePhoto(await picture(), mug: 'alpha');
      expect(problemOf(await send(outbox())), RelayProblem.noAnswer);
      fake
        ..override = null
        ..log.clear();
      expect(await send(outbox()), isA<RelaySent>());
      expect(fake.log.single, startsWith('POST'));
      expect(files(), isEmpty);
    });

    test('two taps upload once; cancel and delete stop it', () async {
      final stuck = Completer<http.Response>();
      final uploading = Completer<void>();
      fake.override = (r) {
        if (r.method != 'PUT') return null;
        if (!uploading.isCompleted) uploading.complete();
        return stuck.future;
      };
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      final first = send(box);
      final second = send(box);
      await uploading.future;
      expect(box.sendingPhoto, isTrue);
      box.cancelPhotoSend();
      expect(problemOf(await first), RelayProblem.cancelled);
      expect(problemOf(await second), RelayProblem.cancelled);
      expect(box.sendingPhoto, isFalse);
      expect(fake.log, hasLength(2));
      expect(await box.photo(), isNotNull);

      final third = send(box);
      await box.deletePhoto();
      expect(
        problemOf(await third),
        anyOf(RelayProblem.cancelled, RelayProblem.noDraft),
      );
      expect(files(), isEmpty);
    });

    /// The relay never answers a [method] request, until [holding] is unset.
    Completer<void> hang(String method) {
      final reached = Completer<void>();
      fake.override = (r) {
        if (r.method != method || reached.isCompleted) return null;
        reached.complete();
        return Completer<http.Response>().future;
      };
      return reached;
    }

    test('other words while sending: said no to, not queued', () async {
      final gate = Completer<void>();
      final uploading = Completer<void>();
      fake.override = (r) async {
        if (r.method != 'PUT') return null;
        if (!uploading.isCompleted) uploading.complete();
        await gate.future;
        return null;
      };
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      final first = send(box);
      await uploading.future;
      final other = await send(
        box,
        credit: 'Alex',
      ).timeout(const Duration(seconds: 5));
      expect(problemOf(other), RelayProblem.later);
      gate.complete();
      expect(await first, isA<RelaySent>());
      expect(fake.log, hasLength(2));
    });

    test('send right after a retake sends the new photo', () async {
      final uploading = hang('PUT');
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      final old = send(box);
      await uploading.future;
      final draft = await box.savePhoto(await picture(2), mug: 'beta');
      final answer = await send(box).timeout(const Duration(seconds: 5));
      expect((answer as RelaySent).code, relayCode(draft.id));
      expect(fake.posts.last['mug'], 'beta');
      expect(problemOf(await old), RelayProblem.cancelled);
    });

    test('a tap before a retake never sends the new photo', () async {
      final uploading = hang('PUT');
      // Holds the cancelled send in its last step, so the retake is there
      // before the send that waits for it can start.
      Completer<void>? held;
      final box = _Outbox(
        support: () async {
          await held?.future;
          return dir;
        },
        relay: RelayClient(
          base: Uri.parse('https://relay.example'),
          client: fake.client,
        ),
        now: () => now,
      );
      await box.savePhoto(await picture(), mug: 'alpha');
      final old = send(box);
      await uploading.future;
      held = Completer<void>();
      box.cancelPhotoSend();
      final tapped = send(box, credit: 'Alex');
      final retake = box.savePhoto(await picture(2), mug: 'beta');
      // Long enough for the new picture to be hashed and to wait its turn.
      await Future<void>.delayed(const Duration(seconds: 1));
      held.complete();
      await old;
      await retake;
      await tapped.timeout(const Duration(seconds: 5));
      expect(
        fake.posts.where((p) => p['mug'] == 'beta'),
        isEmpty,
        reason: 'the words were given for the other photo',
      );
      expect((await box.photo())!.terms, isEmpty);
    });

    test('cancel also stops the send that waits for a cancelled one', () async {
      final uploading = hang('PUT');
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      final old = send(box);
      await uploading.future;
      box.cancelPhotoSend();
      final again = send(box, credit: 'Alex');
      box.cancelPhotoSend();
      await old;
      expect(
        problemOf(await again.timeout(const Duration(seconds: 5))),
        RelayProblem.cancelled,
      );
      expect(fake.log, hasLength(2));
    });

    test(
      'a tap for the old photo during a retake never sends the new',
      () async {
        final box = outbox();
        final clock = Stopwatch()..start();
        await box.savePhoto(await picture(), mug: 'alpha');
        final length = clock.elapsed;
        var during = 0;
        for (var i = 0; i < 60; i++) {
          final old = await box.savePhoto(await picture(), mug: 'alpha');
          final next = await picture(2);
          var saved = false;
          final retake = box
              .savePhoto(next, mug: 'beta')
              .then((_) => saved = true);
          // From the start of the save to well past its end.
          await Future<void>.delayed(length * (i / 40));
          if (!saved) during++;
          await send(box, page: old);
          await retake;
          expect(
            fake.posts.where((p) => p['mug'] == 'beta'),
            isEmpty,
            reason: 'run $i',
          );
        }
        expect(during, greaterThan(0), reason: 'no tap hit a save');
      },
    );

    test('the same words for another photo while sending: later', () async {
      final gate = Completer<void>();
      final uploading = Completer<void>();
      fake.override = (r) async {
        if (r.method != 'PUT') return null;
        if (!uploading.isCompleted) uploading.complete();
        await gate.future;
        return null;
      };
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      final first = send(box);
      await uploading.future;
      final other = PhotoDraft(
        id: shown!.id,
        mug: 'beta',
        sha256: 'f' * 64,
        bytes: shown!.bytes,
        created: now,
      );
      final answer = await send(
        box,
        page: other,
      ).timeout(const Duration(seconds: 5));
      expect(problemOf(answer), RelayProblem.later);
      gate.complete();
      expect(await first, isA<RelaySent>());
    });

    test('cancel during the reserve: no upload, the draft stays', () async {
      final reserving = hang('POST');
      final box = outbox();
      final draft = await box.savePhoto(await picture(), mug: 'alpha');
      final answer = send(box);
      await reserving.future;
      box.cancelPhotoSend();
      expect(problemOf(await answer), RelayProblem.cancelled);
      expect(fake.log, ['POST ${draft.id}']);
      expect((await box.photo())!.id, draft.id);
    });

    test('other terms take a new id', () async {
      fake.override = (_) => FakeRelay.refuse(503, 'later');
      final box = outbox();
      await box.savePhoto(await picture(), mug: 'alpha');
      await send(box);
      final first = (await box.photo())!;
      await box.sendPhoto(
        shown: shown!,
        terms: '2028-1',
        lang: 'nb',
        version: '0.3.0',
        credit: 'Kim',
      );
      final second = (await box.photo())!;
      expect(second.terms, '2028-1');
      expect(second.id, isNot(first.id));
    });

    test('no draft: nothing is requested', () async {
      expect(problemOf(await send(outbox())), RelayProblem.noDraft);
      expect(fake.log, isEmpty);
    });

    test('no relay address: kept, nothing requested', () async {
      final box = outbox(sends: false);
      await box.savePhoto(await picture(), mug: 'alpha');
      expect(problemOf(await send(box)), RelayProblem.off);
      expect(await box.photo(), isNotNull);
      expect(fake.log, isEmpty);
    });
  });

  group('the files', () {
    test('killed between photo and JSON: the old draft is whole', () async {
      final draft = await outbox().savePhoto(await picture(), mug: 'alpha');
      // What a second save leaves when it dies before its JSON is renamed.
      at('photo-0000000000000000.jpg').writeAsBytesSync([1, 2]);
      at('photo.json.tmp').writeAsStringSync('{"v":1,');
      at('photo-1111111111111111.jpg.tmp').writeAsBytesSync([1]);
      age();
      final box = outbox();
      expect((await box.photo())!.id, draft.id);
      await box.sweep();
      expect(files(), {'photo.json', draft.fileName});
    });

    test('killed before the first JSON: the picture is swept', () async {
      at('photo-0000000000000000.jpg')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1]);
      age();
      expect(await outbox().photo(), isNull);
      await outbox().sweep();
      expect(files(), isEmpty);
    });

    test('a sweep leaves files younger than an hour alone', () async {
      // What a save in progress looks like to another sweep.
      for (final name in [
        'photo-0000000000000000.jpg',
        'photo-1111111111111111.jpg.tmp',
        'photo.json.tmp',
      ]) {
        at(name)
          ..createSync(recursive: true)
          ..writeAsBytesSync([1])
          ..setLastModifiedSync(now.subtract(const Duration(minutes: 59)));
      }
      await outbox().sweep();
      expect(files(), hasLength(3));
      now = now.add(const Duration(minutes: 1));
      await outbox().sweep();
      expect(files(), isEmpty);
    });

    test('a draft whose picture is gone or cut is dropped', () async {
      final draft = await outbox().savePhoto(await picture(), mug: 'alpha');
      at(draft.fileName).writeAsBytesSync([1, 2, 3]);
      expect(await outbox().photo(), isNull);
      expect(files(), isEmpty);
    });

    test('a cut or newer draft is no draft, and goes when old', () async {
      for (final text in ['{"v":1,"id":"ab', '{"v":2}', '[]', '']) {
        at('report.json')
          ..createSync(recursive: true)
          ..writeAsStringSync(text);
        at('photo.json').writeAsStringSync(text);
        at('photo-0000000000000000.jpg').writeAsBytesSync([1]);
        final box = outbox();
        expect(await box.report(), isNull, reason: text);
        expect(await box.photo(), isNull, reason: text);
        expect(problemOf(await send(box)), RelayProblem.noDraft);
        now = DateTime.now();
        await box.sweep();
        expect(files(), hasLength(3), reason: 'a newer app may read them');
        now = DateTime.now().add(const Duration(days: 31));
        await box.sweep();
        expect(files(), isEmpty, reason: text);
      }
    });

    test('a new text replaces a draft that cannot be read', () async {
      at('report.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"v":2}');
      await outbox().saveReport(content);
      expect((await outbox().report())!.content, content);
    });

    test('the 30 days count from the last edit of the text', () async {
      await outbox().saveReport(content);
      now = now.add(const Duration(days: 29));
      const more = ReportContent(kind: ReportKind.idea, text: 'later');
      await outbox().saveReport(more);
      now = now.add(const Duration(days: 29));
      // The same text again is no edit.
      await outbox().saveReport(more);
      expect((await outbox().report())!.content, more);
      now = now.add(const Duration(days: 1));
      expect(await outbox().report(), isNull);
    });

    test('a draft that cannot be deleted says so', () async {
      await outbox().saveReport(content);
      await IOOverrides.runZoned(
        () => expectLater(
          outbox().deleteReport(),
          throwsA(isA<FileSystemException>()),
        ),
        createFile: _StuckFile.new,
      );
    });

    test('a sent code is kept until seen', () async {
      final answer = await outbox().sendReport(content) as RelaySent;
      expect(files(), {'sent.json'});
      expect(at('sent.json').readAsStringSync(), isNot(contains('shelf')));
      expect(at('sent.json').readAsStringSync(), isNot(contains('a@b')));
      expect(await outbox().sentCode(), answer.code);
      await outbox().codeSeen('AAAA-BBBB');
      expect(await outbox().sentCode(), answer.code);
      await outbox().codeSeen(answer.code);
      expect(await outbox().sentCode(), isNull);
      expect(files(), isEmpty);
    });

    test('a sweep removes a code after 30 days', () async {
      await outbox().sendReport(content);
      now = now.add(const Duration(days: 29));
      await outbox().sweep();
      expect(files(), {'sent.json'});
      now = now.add(const Duration(days: 1));
      await outbox().sweep();
      expect(files(), isEmpty);
    });

    test('drafts older than 30 days are swept', () async {
      await outbox().saveReport(content);
      await outbox().savePhoto(await picture(), mug: 'alpha');
      now = now.add(const Duration(days: 29));
      await outbox().sweep();
      expect(files(), hasLength(3));
      now = now.add(const Duration(days: 1));
      await outbox().sweep();
      expect(files(), isEmpty);
    });

    test('an expired draft is not sent', () async {
      await outbox().savePhoto(await picture(), mug: 'alpha');
      now = now.add(const Duration(days: 30));
      expect(problemOf(await send(outbox())), RelayProblem.noDraft);
      expect(fake.log, isEmpty);
    });

    test('sweep with no outbox at all does nothing', () async {
      await outbox().sweep();
      expect(files(), isEmpty);
    });

    test('a full phone: nothing is sent and the old draft stays', () async {
      await outbox().saveReport(content);
      final draft = await outbox().savePhoto(await picture(), mug: 'alpha');
      // /dev/full gives "no space left" to whatever is written there. The
      // app's clean-up may or may not get rid of such a link.
      void unfill(String name) {
        final link = Link(at(name).path);
        if (link.existsSync()) link.deleteSync();
      }

      void fill(String name) {
        unfill(name);
        Link(at(name).path).createSync('/dev/full');
      }

      const more = ReportContent(kind: ReportKind.problem, text: 'More');

      fill('report.json.tmp');
      expect(problemOf(await outbox().sendReport(more)), RelayProblem.notSaved);
      fill('report.json.tmp');
      await expectLater(
        outbox().saveReport(more),
        throwsA(
          isA<FileSystemException>().having(
            (e) => e.osError?.errorCode,
            'no space',
            28,
          ),
        ),
      );
      fill('photo.json.tmp');
      expect(problemOf(await send(outbox())), RelayProblem.notSaved);
      fill('photo.json.tmp');
      await expectLater(
        outbox().savePhoto(await picture(2), mug: 'alpha'),
        throwsA(isA<FileSystemException>()),
      );
      expect(fake.log, isEmpty);
      expect((await outbox().report())!.content, content);
      expect((await outbox().photo())!.id, draft.id);
      unfill('report.json.tmp');
      unfill('photo.json.tmp');
      expect(files(), {'report.json', 'photo.json', draft.fileName});
    }, skip: File('/dev/full').existsSync() ? false : 'needs /dev/full');
  });
}
