// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which papers prove goods without VAT: the app's rule against the table of the server's own test.
import 'dart:io';

import 'package:deskilo/features/money/domain/goods_proof.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/tests/database/goods_proofs.sql').readAsStringSync();
  final rows = sql.substring(sql.indexOf('-- BEGIN GOODS PROOF CASES'), sql.indexOf('-- END GOODS PROOF CASES'));
  final cases = [
    for (final row in RegExp(r"^\s+\((\d+), '(\w+)', '(\w+)', (true|false), '([^']*)', '([^']*)', '(.*)'\)[,;]?$", multiLine: true).allMatches(rows)) row,
  ];

  test('the table is read whole', () => expect(cases, hasLength('\n  ('.allMatches(rows).length)));

  for (final c in cases) {
    test('case ${c[1]}: ${c[7]}', () {
      final said = goodsProofMissing(
        way: c[2]!,
        sender: c[3]!,
        alone: c[4] == 'true',
        papers: [
          for (final p in c[5]!.split(',').where((p) => p.isNotEmpty))
            (kind: GoodsProofKind.of(p.split(':').first)!, issuer: p.split(':').last),
        ],
      );
      expect(said.map((g) => g.wire).join(','), c[6]);
    });
  }

  test('the papers of goods delivered in December are looked for on 10 January, those of an export on the day of the delivery', () {
    expect(goodsProofDay('union', DateTime.utc(2025, 12, 31)), DateTime.utc(2026, 1, 10));
    expect(goodsProofDay('export', DateTime.utc(2025, 12, 31)), DateTime.utc(2025, 12, 31));
  });
}
