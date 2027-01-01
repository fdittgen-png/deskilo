// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The shared table sorts a text as a reader expects: Élodie under E, small and capital letters alike. Codes keep the order of
// their characters, numbers and dates theirs; a name is folded once for a sort, however long the list is.
import 'package:deskilo/core/ui/kit/records_table_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show DocumentNumber;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The rows of [rows] in the order the table shows them, sorted by [key].
List<T> _sorted<T>(
  List<T> rows,
  Comparable<Object?> Function(T row) key, {
  bool ascending = true,
  bool sortsAsWritten = false,
}) => queryRows(
  rows,
  RecordsQuery(sortColumn: 'c', ascending: ascending),
  searchText: (r) => '$r',
  chips: const [],
  columns: [
    RecordColumn(id: 'c', label: 'c', cell: (_, r) => Text('$r'), sortKey: key, sortsAsWritten: sortsAsWritten),
  ],
);

void main() {
  test('a name with an accent stands under its letter, both ways', () {
    const names = ['Zoé', 'emma', 'Élodie', 'Zoe', 'Ángel'];
    expect(_sorted(names, (n) => n), ['Ángel', 'Élodie', 'emma', 'Zoe', 'Zoé']);
    expect(_sorted(names, (n) => n, ascending: false), ['Zoé', 'Zoe', 'emma', 'Élodie', 'Ángel']);
  });

  test('codes keep the order of their characters', () {
    const codes = ['a2', 'B1', 'A_1', 'AB1', '0012', '12', '100'];
    expect(_sorted(codes, (c) => c, sortsAsWritten: true), [...codes]..sort());
    expect(_sorted(codes, (c) => c, sortsAsWritten: true), ['0012', '100', '12', 'AB1', 'A_1', 'B1', 'a2']);
  });

  test('document numbers stand in the order of their series, both ways', () {
    const numbers = ['INV-2027-0001', 'INV-2026-10000', 'CN-2026-0007', 'INV-2026-9999'];
    const ordered = ['CN-2026-0007', 'INV-2026-9999', 'INV-2026-10000', 'INV-2027-0001'];
    expect(_sorted(numbers, DocumentNumber.new), ordered);
    expect(_sorted(numbers, DocumentNumber.new, ascending: false), ordered.reversed);
  });

  test('numbers and dates are sorted as such, and equal rows keep their order', () {
    expect(_sorted([10, 9, 100], (n) => n), [9, 10, 100]);
    final days = [DateTime.utc(2026, 12, 2), DateTime.utc(2026, 2, 12)];
    expect(_sorted(days, (d) => d), days.reversed);
    expect(_sorted(['b', 'a', 'c'], (_) => 'same'), ['b', 'a', 'c']);
    expect(_sorted(['b', 'a', 'c'], (_) => 'same', ascending: false), ['b', 'a', 'c']);
  });

  test('each row is asked for its text once, in a list of five thousand', () {
    final rows = [for (var i = 0; i < 5000; i++) 'Élève ${(i * 7919) % 5000}'];
    var asked = 0;
    final sorted = _sorted(rows, (r) {
      asked++;
      return r;
    });
    expect(asked, rows.length);
    expect(sorted.first, 'Élève 0');
    expect(sorted, hasLength(rows.length));
  });
}
