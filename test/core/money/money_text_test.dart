// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2385 — the one plain money formatter of the exports: the currency's
// grain, integer arithmetic, a chosen separator.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the currency decides the grain', () {
    expect(minorToText(1250, 'EUR'), '12.50');
    expect(minorToText(1250, 'JPY'), '1250');
    expect(minorToText(1250, 'KWD'), '1.250');
  });

  test('the sign survives below one unit, or goes when asked', () {
    expect(minorToText(-5, 'EUR'), '-0.05');
    expect(minorToText(-1250, 'EUR', absolute: true), '12.50');
    expect(minorToText(0, 'EUR'), '0.00');
  });

  test('a comma for the French and German files', () {
    expect(minorToText(13055, 'EUR', decimalSeparator: ','), '130,55');
  });

  test('agrees with the double formatting it replaced, cent by cent', () {
    for (var cents = -100100; cents <= 100100; cents += 7) {
      expect(minorToText(cents, 'EUR'), (cents / 100).toStringAsFixed(2));
    }
  });

  group('#4938 -- textToMinor reads a plain amount at its currency\'s grain, never rounding', () {
    test('two digits: EUR, GBP, CHF, USD', () {
      for (final c in ['EUR', 'GBP', 'CHF', 'USD']) {
        expect(textToMinor('12.5', c), 1250, reason: c);
        expect(textToMinor('12.50', c), 1250, reason: c);
        expect(textToMinor('-0.05', c), -5, reason: c);
        expect(textToMinor('1.234', c), isNull, reason: '$c has two decimals');
      }
    });
    test('none: JPY', () {
      expect(textToMinor('1500', 'JPY'), 1500);
      expect(textToMinor('1500.5', 'JPY'), isNull);
    });
    test('three: BHD', () {
      expect(textToMinor('1.250', 'BHD'), 1250);
      expect(textToMinor('1.25', 'BHD'), 1250);
      expect(textToMinor('1.2345', 'BHD'), isNull);
    });
    test('the inverse of minorToText', () {
      for (final c in ['EUR', 'JPY', 'BHD']) {
        for (final m in [0, 5, 1250, -987654]) {
          expect(textToMinor(minorToText(m, c), c), m, reason: '$c $m');
        }
      }
    });
    test('not a number is null', () {
      expect(textToMinor('', 'EUR'), isNull);
      expect(textToMinor('12,50', 'EUR'), isNull);
    });
  });
}
