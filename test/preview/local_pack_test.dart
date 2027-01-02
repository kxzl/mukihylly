import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/preview/local_pack.dart';

import '../helpers/fake_pack.dart';

final Uri base = Uri.parse('http://preview.test/localpack/');

Future<Map<String, LocalPackEntry>?> deal(
  http.Response Function(http.Request) answer,
  List<String> ids,
) => http.runWithClient(
  () => LocalPackImages.deal(base, ids),
  () => MockClient((request) async => answer(request)),
);

http.Response index(List<Map<String, Object?>> entries) =>
    http.Response(jsonEncode({'entries': entries}), 200);

void main() {
  test('entries are dealt out in order, every fifth mug gets none', () async {
    final got = await deal((request) {
      expect(request.url, base.resolve('index.json'));
      return index([
        {
          'name': 'a.webp',
          'cutout': true,
          'foot': [128, 256, 504],
        },
        {'name': 'b.webp'},
      ]);
    }, ['m0', 'm1', 'm2', 'm3', 'm4', 'm5']);

    expect(got!.keys, ['m0', 'm1', 'm2', 'm3', 'm5']);
    const foot = (left: 0.25, right: 0.5, row: 504 / 512);
    expect(got['m0'], (name: 'a.webp', cutout: true, foot: foot));
    expect(got['m1'], (name: 'b.webp', cutout: false, foot: null));
    expect(got['m2'], got['m0'], reason: 'wraps round');
  });

  test('no index, a bad index or an empty one gives null', () async {
    expect(await deal((_) => http.Response('', 404), ['m0']), isNull);
    expect(await deal((_) => http.Response('[]', 200), ['m0']), isNull);
    expect(await deal((_) => index([]), ['m0']), isNull);
    expect(
      await http.runWithClient(
        () => LocalPackImages.deal(base, ['m0']),
        () => MockClient((_) async => throw http.ClientException('down')),
      ),
      isNull,
    );
  });

  test('the images answer with a served file and the flag', () async {
    final probe = PackProbe(
      // Never touched: the preview class reads no pack.
      Directory.systemTemp,
    );
    addTearDown(probe.dispose);
    final images = LocalPackImages(
      pack: probe.pack,
      refresh: probe.refresh,
      byMug: {
        'm0': (
          name: 'a.webp',
          cutout: true,
          foot: (left: 0.25, right: 0.5, row: 0.98),
        ),
      },
      base: base,
    );
    addTearDown(images.dispose);
    const cut = Mug(id: 'm0', name: 'Cut');
    const none = Mug(id: 'm1', name: 'None');

    expect(images.active, isTrue);
    expect(
      (images.forMug(cut) as NetworkImage).url,
      'http://preview.test/localpack/a.webp',
    );
    expect(images.isCutout(cut), isTrue);
    expect(images.forMug(none), isNull);
    expect(images.isCutout(none), isFalse);
    expect(images.footOf(cut)?.left, 0.25);
    expect(images.footOf(none), isNull);
    final own = MemoryImage(tinyPng);
    expect(images.forMug(cut, own: own), same(own));
  });

  test('no name under the local pictures, whatever the pack says', () async {
    final temp = Directory.systemTemp.createTempSync('localpack');
    addTearDown(() => temp.deleteSync(recursive: true));
    await writePack(temp, [1], credits: {1: 'Test Person'});
    final probe = PackProbe(temp);
    addTearDown(probe.dispose);
    final images = LocalPackImages(
      pack: probe.pack,
      refresh: probe.refresh,
      byMug: const {},
      base: base,
    );
    addTearDown(images.dispose);
    final opened = Completer<void>();
    images.addListener(opened.complete);
    probe.install();
    await opened.future;
    const mug = Mug(
      id: 'm1',
      name: 'Lantern',
      image: 'm1.webp',
      photoCredit: 'Test Person',
    );

    expect(images.creditOf(mug), isNull);
  });
}
