import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/config.dart';
import 'package:mukihylly/logic/relay_code.dart';

void main() {
  test('the code is the one the relay makes (tools/relay/test/codes.json)', () {
    expect(relayCode('AAAAAAAAAAAAAAAAAAAAAA'), 'H9DX-PK61');
    expect(relayCode('abcdefghijklmnopqrstuv'), 'YTFS-PW6H');
    expect(relayCode('Zz09-_Zz09-_Zz09-_Zz09'), 'QVF6-4X0Y');
  });

  test('a send id is 22 base64url characters and new each time', () {
    final shape = RegExp(r'^[A-Za-z0-9_-]{22}$');
    final ids = {for (var i = 0; i < 200; i++) newSendId()};
    expect(ids, hasLength(200));
    expect(ids.every(shape.hasMatch), isTrue);
    expect(newSendId(Random(1)), newSendId(Random(1)));
  });

  test('an e-mail the relay would refuse is not valid', () {
    expect(validRelayEmail('a@b.no'), isTrue);
    expect(validRelayEmail('${'a' * 249}@b.no'), isTrue);
    for (final bad in [
      '',
      'a',
      'a@@b',
      'a b@c.no',
      '<a@b.no>',
      'a\u200b@b.no',
      '${'a' * 250}@b.no',
    ]) {
      expect(validRelayEmail(bad), isFalse, reason: bad);
    }
  });

  test('only a plain https host is a relay address', () {
    expect(AppConfig.parseRelayUrl('https://relay.example')?.host, isNotNull);
    expect(AppConfig.parseRelayUrl('https://relay.example/'), isNotNull);
    for (final bad in [
      '',
      'http://relay.example',
      'relay.example',
      'https://',
      'https://relay.example/x',
      'https://relay.example?a=1',
      'https://user@relay.example',
    ]) {
      expect(AppConfig.parseRelayUrl(bad), isNull, reason: bad);
    }
  });

  test('a build without the defines has no relay and no photo upload', () {
    expect(AppConfig.relayUrl, isNull);
    expect(AppConfig.photoUpload, isFalse);
    AppConfig.debugRelayUrl = 'http://relay.example';
    addTearDown(() => AppConfig.debugRelayUrl = null);
    expect(AppConfig.relayUrl, isNull);
  });
}
