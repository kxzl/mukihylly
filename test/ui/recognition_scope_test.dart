import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/mug_matcher.dart';
import 'package:mukihylly/ui/recognition_scope.dart';

class _Matcher implements MugMatcher {
  @override
  Future<MatchResult> match(Uint8List cutout) async =>
      const MatchResult(top: [], autoAdd: false);

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('gives the matcher below it', (tester) async {
    final matcher = _Matcher();
    MugMatcher? seen;
    await tester.pumpWidget(
      RecognitionScope(
        matcher: matcher,
        child: Builder(
          builder: (context) {
            seen = RecognitionScope.maybeOf(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen, same(matcher));
  });

  testWidgets('null matcher, or no scope at all: null', (tester) async {
    final seen = <MugMatcher?>[];
    Widget probe() => Builder(
      builder: (context) {
        seen.add(RecognitionScope.maybeOf(context));
        return const SizedBox();
      },
    );
    await tester.pumpWidget(RecognitionScope(matcher: null, child: probe()));
    await tester.pumpWidget(probe());
    expect(seen, [null, null]);
  });

  testWidgets('a new matcher rebuilds what asked for it', (tester) async {
    var builds = 0;
    Widget scope(MugMatcher? m) => RecognitionScope(
      matcher: m,
      child: Builder(
        builder: (context) {
          builds++;
          RecognitionScope.maybeOf(context);
          return const SizedBox();
        },
      ),
    );
    await tester.pumpWidget(scope(null));
    await tester.pumpWidget(scope(_Matcher()));
    expect(builds, 2);
  });
}
