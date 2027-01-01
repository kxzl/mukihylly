/// The ids and codes of what is sent to the relay. Pure.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

const String _crockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// A new send id: 128 random bits as 22 base64url characters. It is a secret
/// between the app and the relay and is never shown.
String newSendId([Random? random]) {
  final r = random ?? Random.secure();
  return base64Url
      .encode([for (var i = 0; i < 16; i++) r.nextInt(256)])
      .substring(0, 22);
}

/// The code the user sees for [id], `XXXX-XXXX`: the first 40 bits of SHA-256
/// of the id as text, in Crockford base32. The relay makes the same one
/// (`tools/relay/src/code.ts`).
String relayCode(String id) {
  final hash = sha256.convert(utf8.encode(id)).bytes;
  var n = 0;
  for (var i = 0; i < 5; i++) {
    n = (n << 8) | hash[i];
  }
  final s = [for (var i = 7; i >= 0; i--) _crockford[(n >> (i * 5)) & 31]]
      .join();
  return '${s.substring(0, 4)}-${s.substring(4)}';
}

/// The longest text of a report, in code points.
const int maxReportText = 3000;

/// The longest name shown with a photo, in code points.
const int maxCredit = 60;

/// Whether the relay takes [email]: one `@`, no spaces, control or hidden
/// characters or angle brackets, at most 254 code points.
bool validRelayEmail(String email) =>
    email.runes.length <= 254 &&
    RegExp(r'^[^@]+@[^@]+$').hasMatch(email) &&
    !RegExp(
      r'[\s\p{C}\p{Default_Ignorable_Code_Point}\u2800<>]',
      unicode: true,
    ).hasMatch(email);
