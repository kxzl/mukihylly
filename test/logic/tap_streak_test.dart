import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/tap_streak.dart';

void main() {
  final t0 = DateTime(2026, 12, 21, 12);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  test('the fifth tap within the window completes the streak', () {
    final s = TapStreak();
    expect(
      [for (var i = 0; i < 5; i++) s.tap(at(i * 1500))],
      [false, false, false, false, true],
    );
  });

  test('a gap over the window starts the count again', () {
    final s = TapStreak();
    for (var i = 0; i < 4; i++) {
      s.tap(at(i * 500));
    }
    expect(s.tap(at(1500 + 2001)), isFalse);
    expect(s.count, 1);
  });

  test('a gap of exactly the window still counts', () {
    final s = TapStreak(needed: 2);
    s.tap(at(0));
    expect(s.tap(at(2000)), isTrue);
  });

  test('after a streak the count starts from zero', () {
    final s = TapStreak(needed: 2);
    s.tap(at(0));
    expect(s.tap(at(100)), isTrue);
    expect(s.count, 0);
    expect(s.tap(at(200)), isFalse);
    expect(s.tap(at(300)), isTrue);
  });

  test('reset forgets the taps', () {
    final s = TapStreak()..tap(at(0));
    s.reset();
    expect(s.count, 0);
  });
}
