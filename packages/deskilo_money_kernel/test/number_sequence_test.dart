// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A series never shortens a number: one that has used all its digits gets one more, and the series says so beforehand, from the
// last tenth of its numbers on.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:test/test.dart';

void main() {
  NumberSequence at(int next, {int digits = 4}) =>
      NumberSequence.defaultsFor('invoice').copyWith(digits: digits, nextValue: next, stored: true);

  test('a number that has used its digits gets one more, and is read back whole', () {
    final texts = [for (final n in [7, 9999, 10000, 10001]) at(n).format(n, DateTime(2026))];
    expect(texts, ['INV-2026-0007', 'INV-2026-9999', 'INV-2026-10000', 'INV-2026-10001']);
    expect(texts.map(at(1).counterOf), [7, 9999, 10000, 10001]);
    expect(at(1, digits: 2).format(10000, DateTime(2026)), 'INV-2026-10000', reason: 'narrowed after it had issued more');
  });

  test('the last tenth of the numbers with the digits of a series says from which number on they are longer', () {
    expect([for (final next in [1, 8999, 9000, 9999, 10000, 12000]) at(next).longerFrom], [null, null, 10000, 10000, null, null]);
    expect([for (final next in [8, 9, 10]) at(next, digits: 1).longerFrom], [null, 10, null]);
    expect([for (final next in [899999999, 900000000]) at(next, digits: 9).longerFrom], [null, 1000000000]);
  });
}
