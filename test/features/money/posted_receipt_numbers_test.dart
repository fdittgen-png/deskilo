// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the payments of an invoice are numbered in a file of a local book, also when two closed months each told a first
// payment of the same invoice.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// The numbers a file gives to payments of one invoice that are booked as [parts], one day after the other.
List<String> _numbers(List<int> parts) => [
  for (final (_, _, entries) in safTPostedJournals([
    for (final (n, part) in parts.indexed)
      Posting(
        journal: PostingJournal.bank,
        date: DateTime(2026, 12, n + 1),
        kind: PostingKind.receipt,
        documentId: 'b',
        documentNumber: 'INV-B',
        lines: const [],
        part: part,
      ),
  ]))
    for (final t in entries) t.id,
];

void main() {
  test('a doubled first payment takes the lowest free number and the others keep theirs', () {
    expect(_numbers([1, 1, 3]), ['BQ-INV-B', 'BQ-INV-B-2', 'BQ-INV-B-3']);
    expect(_numbers([1, 1, 2]), ['BQ-INV-B', 'BQ-INV-B-3', 'BQ-INV-B-2']);
  });

  test('without a further payment, or without a doubled one, the numbers are counted on', () {
    expect(_numbers([1, 1]), ['BQ-INV-B', 'BQ-INV-B-2']);
    expect(_numbers([1, 2, 3]), ['BQ-INV-B', 'BQ-INV-B-2', 'BQ-INV-B-3']);
    expect(_numbers([2, 3]), ['BQ-INV-B-2', 'BQ-INV-B-3']);
  });
}
