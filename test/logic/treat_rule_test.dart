import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/treat_rule.dart';

void main() {
  final first = DateTime(2026, 12, 1, 23, 59);

  TreatProgress at(int daysLater, int owned, {DateTime? firstRun}) =>
      treatProgress(
        firstRun: firstRun ?? first,
        now: DateTime(2026, 12, 1 + daysLater, 0, 1),
        ownedCount: owned,
      );

  test('13 days and 9 owned mugs do not unlock', () {
    expect(at(13, 9).unlocked, isFalse);
  });

  test('14 days alone unlock', () {
    expect(at(14, 0).unlocked, isTrue);
  });

  test('10 owned mugs alone unlock', () {
    expect(at(0, 10).unlocked, isTrue);
  });

  test('days are calendar days, not 24 hour blocks', () {
    // One minute past midnight is already the next day.
    expect(at(1, 0).daysUsed, 1);
    expect(at(14, 0).daysUsed, 14);
  });

  test('days left count down and stop at zero', () {
    expect(at(0, 0).daysLeft, 14);
    expect(at(5, 0).daysLeft, 9);
    expect(at(13, 0).daysLeft, 1);
    expect(at(30, 0).daysLeft, 0);
  });

  test('no first run counts as day zero, a clock set back as day zero', () {
    final now = DateTime(2026, 12, 8);
    expect(treatProgress(firstRun: null, now: now, ownedCount: 0).daysUsed, 0);
    expect(
      treatProgress(
        firstRun: DateTime(2027, 1, 1),
        now: now,
        ownedCount: 0,
      ).daysUsed,
      0,
    );
  });

  test('the same 14 days across a clock change', () {
    // Daylight saving ends on 2026-10-25 in Norway.
    final p = treatProgress(
      firstRun: DateTime(2026, 10, 20),
      now: DateTime(2026, 11, 3),
      ownedCount: 0,
    );
    expect(p.daysUsed, 14);
    expect(p.unlocked, isTrue);
  });
}
