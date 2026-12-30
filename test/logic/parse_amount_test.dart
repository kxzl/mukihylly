import 'package:flutter_test/flutter_test.dart';
import 'package:mukihylly/logic/parse_amount.dart';

void main() {
  final cases = <double?, List<String>>{
    1200: ['1200', '1.200', '1,200', '1 200', '1\u00a0200', '1\u202f200'],
    1200.5: [
      '1200,5',
      '1200.50',
      '1.200,50',
      '1,200.50',
      '1 200,50',
      '1\u00a0200,50',
    ],
    25.5: ['25,5', '25.50', ' 25,5 '],
    25: ['25', '25,', '25.'],
    0.5: [',5'],
    1234567: ['1.234.567', '1,234,567', '1 234 567'],
    null: [
      '',
      ' ',
      '.',
      '-3',
      '3x',
      '1 20',
      '12 00',
      '1.2345',
      '1234.567',
      '1.20.000',
      '1.234.5',
      '1 200.000',
      '1,200.000,5',
      '.500',
    ],
  };
  for (final MapEntry(key: number, value: texts) in cases.entries) {
    test('reads $number', () {
      for (final text in texts) {
        expect(parseAmount(text), number, reason: '"$text"');
      }
    });
  }
}
