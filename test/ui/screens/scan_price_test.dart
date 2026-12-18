import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/strings.dart';

import 'scan_live_test.dart' as live;
import 'scan_screen_test.dart' as base;

/// The catalog's rough price on the scan results. In the fixture catalog
/// "gamma" has a value range of 20 to 40 EUR and "alpha" and "beta" have none.
final String gammaPrice = Strings.scanPrice('€20 to €40');

void main() {
  group('suggested price on the confirm card', () {
    testWidgets('shows the catalog range when the mug has one', (tester) async {
      final rig = await live.openLive(tester, [
        live.always(live.matched(base.sure('gamma'))),
      ]);
      await rig.feed(tester, 1600);
      expect(live.confirm, findsOneWidget);
      expect(find.text(gammaPrice), findsOneWidget);
    });

    testWidgets('shows nothing when the mug has none', (tester) async {
      final rig = await live.openLive(tester, [
        live.always(live.matched(base.sure('alpha'))),
      ]);
      await rig.feed(tester, 1600);
      expect(live.confirm, findsOneWidget);
      expect(find.textContaining(Strings.scanPrice('')), findsNothing);
    });
  });

  group('suggested price in the top 5 rows', () {
    testWidgets('only the row of a mug with a value has one', (tester) async {
      final rig = await live.openLive(tester, [
        live.always(live.matched(base.sure('gamma'))),
      ]);
      await rig.feed(tester, 1600);
      await tester.tap(live.no);
      await tester.pumpAndSettle();
      expect(base.choice('gamma'), findsOneWidget);
      expect(base.choice('beta'), findsOneWidget);
      expect(find.text(gammaPrice), findsOneWidget);
      expect(find.textContaining(Strings.scanPrice('')), findsOneWidget);
    });
  });

  group('suggested price in the scan summary', () {
    testWidgets('shown for a mug with a value, not for one without', (
      tester,
    ) async {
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
      expect(find.text(gammaPrice), findsOneWidget);
      expect(find.textContaining(Strings.scanPrice('')), findsOneWidget);
    });
  });
}
