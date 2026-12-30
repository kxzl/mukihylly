import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/app_settings.dart';
import 'package:mukihylly/models/mug.dart';
import 'package:mukihylly/strings.dart';

import 'package:mukihylly/ui/screens/overview/overview_stats.dart';

import 'scan_live_test.dart' as live;
import 'scan_screen_test.dart' as base;

/// The catalog's rough price on the scan results. In the fixture catalog
/// "gamma" has a value range of 20 to 40 EUR and "alpha" and "beta" have none.
final String gammaPrice = Strings.scanPrice('€20 to €40');

Mug mugWith(num low, num high, String currency) => Mug(
  id: 'm',
  name: 'M',
  valueHint: ValueHint(low: low, high: high, currency: currency),
);

void main() {
  group('the price text', () {
    test('a EUR range in EUR, NOK and SEK', () {
      final mug = mugWith(20, 40, 'EUR');
      expect(mugGuideText(mug, DisplayCurrency.eur), '€20 to €40');
      expect(mugGuideText(mug, DisplayCurrency.nok), 'NOK 232 to NOK 464');
    });

    test('a single NOK price (the built catalog) shows as it is in NOK', () {
      final mug = mugWith(289, 289, 'NOK');
      expect(mugGuideText(mug, DisplayCurrency.nok), 'NOK 289');
      expect(mugGuideText(mug, DisplayCurrency.eur), '€25');
    });

    test(
      'nothing without a hint or with a currency the app has no rate for',
      () {
        expect(
          mugGuideText(const Mug(id: 'm', name: 'M'), DisplayCurrency.eur),
          isNull,
        );
        expect(mugGuideText(mugWith(5, 6, 'XYZ'), DisplayCurrency.eur), isNull);
      },
    );
  });

  group('suggested price of a sure look', () {
    testWidgets('is in More when the mug has one', (tester) async {
      final rig = await live.openLive(tester, [
        live.always(live.matched(base.sure('gamma'))),
      ]);
      await rig.feed(tester, 1600);
      await tester.tap(live.more);
      await tester.pumpAndSettle();
      expect(find.text(gammaPrice), findsOneWidget);
    });

    testWidgets('shows nothing when the mug has none', (tester) async {
      final rig = await live.openLive(tester, [
        live.always(live.matched(base.sure('alpha'))),
      ]);
      await rig.feed(tester, 1600);
      await tester.tap(live.more);
      await tester.pumpAndSettle();
      expect(base.choice('alpha'), findsOneWidget);
      expect(find.textContaining(Strings.scanPrice('')), findsNothing);
    });
  });

  group('suggested price in the top 5 rows', () {
    testWidgets('only the row of a mug with a value has one', (tester) async {
      final rig = await live.openLive(tester, [
        live.always(live.matched(base.unsure(['gamma', 'beta']))),
      ]);
      await rig.feed(tester, 2000);
      await tester.tap(live.more);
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
