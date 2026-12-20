// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5120 -- ONE table of how an amount is read and rounded (test/fixtures/rounding_cases.json), stage by stage: the
// app's rules answer every row here, the server answers the same rows in the pgTAP file generated from the table
// (supabase/tests/database/926_rounding_case_parity.sql, compared below) and the Edge functions in
// supabase/functions/_shared/rounding_cases_test.ts. A row that differs is reported at its FIRST divergent stage.
import 'dart:io';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_rounding_pgtap.dart';
import 'rounding_cases.dart';

void main() {
  test(
    'every currency has the minor digits of the table, an unreviewed one none',
    () {
      for (final c in roundingRows('currencies')) {
        final code = c['code']! as String;
        int? digits;
        try {
          digits = exponentOf(code);
        } on AccountingException {
          digits = null;
        }
        expect(digits, c['minor_digits'], reason: code);
      }
    },
  );

  test('a machine payload is read exactly or refused, never rounded', () {
    for (final c in roundingRows('amounts')) {
      expect(
        amountMinor(c['currency']! as String, c['major']! as String),
        c['minor'],
        reason: '${c['id']}: ${c['why']}',
      );
      if (c['minor'] case final int minor) {
        // and written back as the same canonical text, at the currency's own precision
        final back = AccountingAmount(
          c['currency']! as String,
          minor,
        ).toDecimalString();
        expect(
          amountMinor(c['currency']! as String, back),
          minor,
          reason: '${c['id']} round trip',
        );
      }
    }
  });

  test('every line is rounded once, in its currency, as the table says', () {
    final divergences = [
      for (final c in roundingRows('lines')) ?lineDivergence(c),
    ];
    expect(divergences, isEmpty);
  });

  test(
    'the net in a gross is the table\'s, for an invoice and its credit alike',
    () {
      for (final c in roundingRows('taxes')) {
        final split = vatSplit(
          c['gross']! as int,
          double.parse(c['percent']! as String),
        );
        expect(
          split.netCents,
          c['net'],
          reason: '${c['id']} diverges at the tax stage: ${c['why']}',
        );
        expect(
          split.netCents + split.vatCents,
          c['gross'],
          reason: '${c['id']}: the net and the tax make the gross',
        );
      }
    },
  );

  test('an invoice is the sum of its rounded lines, in one currency only', () {
    final lines = {
      for (final c in roundingRows('lines')) c['id']! as String: c,
    };
    for (final c in roundingRows('invoices')) {
      final parts = [
        for (final id in (c['lines']! as List).cast<String>())
          AccountingAmount(
            lines[id]!['currency']! as String,
            lineAmounts(lines[id]!).gross,
          ),
      ];
      AccountingAmount? total;
      try {
        total = parts.reduce((a, b) => a + b);
      } on AccountingException catch (e) {
        expect(
          e.error,
          AccountingError.currencyMismatch,
          reason: c['id'] as String,
        );
      }
      expect(
        total?.minor,
        c['gross'],
        reason: '${c['id']} diverges at the invoice stage: ${c['why']}',
      );
      expect(total?.currency, c['currency'], reason: c['id'] as String);
    }
  });

  test('the server asks the same cases: the committed pgTAP file is the one the table generates', () {
    expect(
      File(roundingPgtapPath).readAsStringSync(),
      buildRoundingPgtap(roundingFixture),
      reason: 'run: dart run tool/build_rounding_pgtap.dart',
    );
  });
}
