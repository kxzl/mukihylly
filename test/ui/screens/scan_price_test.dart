import 'package:flutter_test/flutter_test.dart';

import 'scan_live_test.dart' as live;
import 'scan_screen_test.dart' as base;

/// The app shows no prices of its own. In the fixture catalog "gamma" has a
/// value range of 20 to 40 EUR, and the scan results show none of it.
final price = find.textContaining('€');

void main() {
  group('no price for a sure look', () {
    testWidgets('More shows the mug without a price', (tester) async {
      final rig = await live.openLive(tester, [
        live.always(live.matched(base.sure('gamma'))),
      ]);
      await rig.feed(tester, 1600);
      await tester.tap(live.more);
      await tester.pumpAndSettle();
      expect(base.choice('gamma'), findsOneWidget);
      expect(price, findsNothing);
    });
  });

  group('no price in the top 5 rows', () {
    testWidgets('no row has one', (tester) async {
      final rig = await live.openLive(tester, [
        live.always(live.matched(base.unsure(['gamma', 'beta']))),
      ]);
      await rig.feed(tester, 2000);
      await tester.tap(live.more);
      await tester.pumpAndSettle();
      expect(base.choice('gamma'), findsOneWidget);
      expect(base.choice('beta'), findsOneWidget);
      expect(price, findsNothing);
    });
  });

  group('no price in the scan summary', () {
    testWidgets('the added mugs have none', (tester) async {
      final w = await base.pumpScan(
        tester,
        matcher: base.ScriptedMatcher([base.sure('alpha'), base.sure('gamma')]),
      );
      await base.shoot(tester);
      await base.waitCount(tester, 1);
      await base.shoot(tester);
      await base.waitCount(tester, 2);
      await tester.pump();
      await tester.tap(base.done);
      await tester.pumpAndSettle();
      expect(w.cameras.single.isOpen, isFalse);
      expect(price, findsNothing);
    });
  });
}
