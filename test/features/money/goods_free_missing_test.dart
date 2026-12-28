// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which goods for a customer abroad are without VAT: the app's rule against the table of the server's own test.
import 'dart:io';

import 'package:deskilo/core/demo/demo_workspace_context.dart' show demoTaxReference;
import 'package:deskilo/features/money/domain/goods_abroad_answer.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';

/// One row of the table, its words as they stand there.
typedef _Case = ({int no, List<String> words, bool said});

void main() {
  final sql = File('supabase/tests/database/goods_free_of_vat.sql').readAsStringSync();
  final rows = sql.substring(sql.indexOf('-- BEGIN GOODS FREE CASES'), sql.indexOf('-- END GOODS FREE CASES'));
  final cases = <_Case>[
    for (final row in RegExp(r"^\s+\((\d+), (.*)\)[,;]$", multiLine: true).allMatches(rows))
      (
        no: int.parse(row[1]!),
        words: [for (final w in RegExp("'((?:[^']|'')*)'").allMatches(row[2]!)) w[1]!],
        said: row[2]!.contains(', true, '),
      ),
  ];
  final taxes = demoTaxReference();

  /// The facts of the row [c], as the server's test makes them.
  GoodsSaleFacts saleOf(_Case c, {String regime = 'vat_registered', bool deposit = false}) => GoodsSaleFacts(
    regime: regime, capacity: c.words[2], vatId: c.words[3], check: c.words[4],
    sender: GoodsSender.of(c.words[8]),
    fromPostal: const {'FR': '34120', 'DE': '10115'}[c.words[0]] ?? '', toPostal: c.words[7],
    deposit: deposit, on: '2026-12-28',
  );

  /// What the app answers for the row [c] with the facts [sale].
  GoodsAbroadAnswer answerOf(_Case c, GoodsSaleFacts sale) => goodsAbroadAnswer(
    customer: c.words[1], treatment: 'auto', seller: c.words[0],
    way: (from: c.words[5], to: c.words[6], said: c.said),
    codeOf: taxes.euCode, abroad: (taxes: taxes, regime: sale.regime, sale: sale),
  );

  test('the table of the server is read whole', () {
    expect(cases, hasLength(RegExp(r'^\s+\(\d', multiLine: true).allMatches(rows).length));
    expect(cases, isNotEmpty);
    expect(cases.every((c) => c.words.length == 11), isTrue);
  });

  for (final c in cases) {
    test('${c.no}: ${c.words[10]}', () => expect(answerOf(c, saleOf(c)).word, c.words[9]));
  }

  test('a deposit stays refused, and a seller that charges no VAT has none to leave out', () {
    final free = cases.firstWhere((c) => c.no == 3);
    expect(answerOf(free, saleOf(free, deposit: true)), GoodsAbroadAnswer.deposit);
    expect(answerOf(free, saleOf(free, regime: 'exempt')), GoodsAbroadAnswer.customerAbroad);
  });

  test('every fact that is missing is named at once, in the order of the server', () {
    final missing = goodsFreeMissing(
      customer: 'DE', seller: 'FR', from: 'FR', to: 'DE', taxes: taxes,
      sale: const GoodsSaleFacts(
        regime: 'vat_registered', capacity: 'unknown', vatId: '', check: 'none', sender: null, fromPostal: '', toPostal: '',
      ),
    );
    expect(missing.map((a) => a.word), ['sender', 'from_postal_code', 'postal_code', 'buyer_capacity', 'buyer_vat_id']);
  });
}
