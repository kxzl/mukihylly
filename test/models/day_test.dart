import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/models/day.dart';

void main() {
  test('a day is written as yyyy-mm-dd, zero padded', () {
    expect(formatDay(DateTime(2026, 3, 5, 23, 59)), '2026-03-05');
    expect(formatDay(DateTime(987, 12, 31)), '0987-12-31');
  });

  test(
    'reads a day, cuts a longer text, refuses a day that does not exist',
    () {
      expect(parseDay('2026-12-08'), DateTime(2026, 12, 8));
      expect(parseDay('2026-12-08T10:11:12'), DateTime(2026, 12, 8));
      expect(parseDay('2026-02-31'), isNull);
      expect(parseDay('2026-2-3'), isNull);
      expect(parseDay(''), isNull);
    },
  );
}
