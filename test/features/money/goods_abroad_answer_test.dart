// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app and the server answer alike for goods that cross a border: every row of the pgTAP file's table is asked here.
import 'dart:io';

import 'package:deskilo/features/money/domain/goods_abroad.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/tests/database/goods_abroad.sql').readAsStringSync();
  final rows = sql.split('-- BEGIN GOODS ABROAD CASES').last.split('-- END GOODS ABROAD CASES').first;
  final cases = [
    for (final row in RegExp(r"^\s+\((\d+), (.*)\)[,;]$", multiLine: true).allMatches(rows))
      [for (final word in RegExp("'((?:[^']|'')*)'").allMatches(row[2]!)) word[1]!],
  ];

  test('the table of the pgTAP file is read whole', () {
    expect(cases, hasLength(RegExp(r'^\s+\(\d', multiLine: true).allMatches(rows).length));
    expect(cases, isNotEmpty);
    expect(cases.every((c) => c.length == 8), isTrue);
  });

  for (final c in cases) {
    test(c[7], () {
      final answer = goodsAbroadAnswer(
        customer: c[0],
        treatment: c[1],
        seller: c[2],
        from: c[3],
        to: c[4],
        said: c[5].isNotEmpty,
        codeOf: (code) => code == 'GR' ? 'EL' : code,
      );
      expect(answer.word, c[6]);
      expect(GoodsAbroadAnswer.of(c[6]), answer);
    });
  }

  test('a word of a newer server is unknown', () => expect(GoodsAbroadAnswer.of('later'), GoodsAbroadAnswer.unknown));
}
