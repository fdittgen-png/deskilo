// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every word the server can answer about goods abroad has a sentence of its own in every language, wherever a refusal is shown.
import 'dart:io';

import 'package:deskilo/features/money/domain/goods_abroad.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/1487_goods_free_of_vat.sql').readAsStringSync();

  /// The body of the function [name] in the migration.
  String body(String name) {
    final at = sql.indexOf('create function public.$name(');
    return sql.substring(at, sql.indexOf(r'$fn$;', at));
  }

  // what goods_free_missing puts in its answer, and what goods_abroad_answer gives after then or else
  final words = {
    for (final m in RegExp(r"array\['(\w+)'\]").allMatches(body('goods_free_missing'))) m[1]!,
    for (final m in RegExp(r"'(\w+)'::text").allMatches(body('goods_free_missing'))) m[1]!,
    for (final m in RegExp(r"(?:then|else) '(\w+)'").allMatches(body('goods_abroad_answer'))) m[1]!,
  }..removeAll(const ['ok', 'free_union', 'free_export', 'union', 'export']);

  test('the words are read from the server', () {
    expect(words, containsAll(['sender', 'from_postal_code', 'vat_check_no_answer', 'third_country', 'home_vat', 'customer_abroad']));
    expect(words.length, greaterThanOrEqualTo(19));
  });

  // what goods_way_clean refuses a document for
  final wayFacts = {for (final m in RegExp(r"detail = '(\w+)'").allMatches(body('goods_way_clean'))) m[1]!};

  for (final locale in AppLocalizations.supportedLocales) {
    final l10n = lookupAppLocalizations(locale);
    test('$locale: who sends the goods and where they go', () {
      expect(wayFacts, {'goods_way', 'goods_way_sender', 'goods_way_to'});
      for (final fact in wayFacts) {
        expect(salesDocumentMissingList(l10n, [fact]), isNot(contains('goods_')), reason: fact);
      }
    });
    test('$locale: a VAT number the customer does not have', () {
      final clean = File('supabase/schema/functions/document_vat_id_clean.sql').readAsStringSync();
      final fact = RegExp(r"detail = '(\w+)'").firstMatch(clean)![1]!;
      expect(salesDocumentMissingList(l10n, [fact]), l10n.documentVatIdField);
    });
    for (final word in {...words, 'charge'}) {
      test('$locale: $word', () {
        if (word != 'charge') expect(GoodsAbroadAnswer.of(word), isNot(GoodsAbroadAnswer.unknown));
        // the names goods_abroad_missing gives them
        final key = switch (word) {
          'customer_country' => 'goods_customer_country',
          'customer_abroad' => 'line_2_goods_cross_border',
          _ => 'line_2_goods_$word',
        };
        for (final said in [standaloneMissingList(l10n, [key]), salesDocumentMissingList(l10n, [key])]) {
          expect(said, isNot(contains('goods_')), reason: 'the word itself is no text');
          expect(said, isNot(contains(word.contains('_') ? word : '_$word')));
          expect(said.length, greaterThan(8));
        }
      });
    }
  }
}
