// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Document numbers stand in the order their series issued them: digits count by their value, so 10000 comes after 9999, and a
// new period after the one before. The order is total and the same as that of the database.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:test/test.dart';

void main() {
  // the list pgTAP 1570 sorts by document_number_key
  const ordered = [
    'F-2026-9999',
    'F-2026-10000',
    'F-2027-0001',
    'S-20000',
    'T-009998',
    'T-9999',
    'T-10000',
    'T-10001',
    'Z-9999',
    'Z-9999/26',
    'Z-10000/26',
  ];

  test('numbers stand in the order of their series: 10000 after 9999, a new period after the one before', () {
    expect([...ordered.reversed]..sort(compareDocumentNumbers), ordered);
    expect(([for (final n in ordered.reversed) DocumentNumber(n)]..sort()).map((n) => n.text), ordered);
  });

  test('every two different numbers have one order, whichever is asked first', () {
    const all = [...ordered, '', '-', '0', '00', '7', '007', '7a', 'a7', 'F-', 'f-9999', 'F-0000', 'F-2026-', 'É-10'];
    for (final a in all) {
      for (final b in all) {
        expect(compareDocumentNumbers(a, b).sign, -compareDocumentNumbers(b, a).sign, reason: '$a and $b');
        expect(compareDocumentNumbers(a, b) == 0, a == b, reason: '$a and $b');
      }
    }
  });

  test('a number without digits, or with more than an integer holds, is compared too', () {
    expect(compareDocumentNumbers('Draft', 'F-1'), isNegative);
    expect(compareDocumentNumbers('F-99999999999999999999', 'F-100000000000000000000'), isNegative);
  });
}
