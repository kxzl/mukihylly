import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'the Play bundle is built with the camera cut-out and no diagnostics',
    () {
      final script = File('tools/release/build_aab.sh').readAsStringSync();
      final defines = [
        for (final m in RegExp(
          r'--dart-define=([A-Z_]+)=(\S+)',
        ).allMatches(script))
          '${m[1]}=${m[2]}',
      ];
      expect(defines, [
        'CATALOG_URL="\$CATALOG_URL"',
        'MUKI_LIVE_SEG=true',
        'MUKI_SPONSORS=false',
      ]);
    },
  );
}
