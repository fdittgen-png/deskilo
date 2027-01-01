// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5850 -- what an invoice line is worth to a paper or an export is asked of
// the model (`supplies`, `bookedLines`, `moneyIn`, `takenOffCents`), never read
// off the sign of its amount: a deposit taken off a final invoice is below zero
// and no payment, and a line of a credit note gives back what it sold.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The files that may read the sign, and why theirs is no such question.
const _mayReadTheSign = {
  'packages/deskilo_invoice_model/lib/src/invoice_line_cash.dart': 'the answer itself',
  'packages/deskilo_invoice_model/lib/src/vat_rate.dart': 'the VAT table of an invoice, which says which lines without a rate it leaves out',
  'lib/features/money/domain/misstated_exports.dart': 'finds the documents the earlier rule got wrong',
  'lib/features/money/domain/month_unbilled.dart': 'entries of the account that stand on no invoice yet',
  'lib/features/money/domain/posting_rules.dart': 'payments and expenses, which it picks by their kind',
  'lib/features/money/presentation/invoice_proforma.dart': 'whether a month has anything to show before its invoice',
  'lib/features/money/presentation/widgets/bank_import_preview_sheet.dart': 'lines of a bank statement',
};

final _sign = RegExp(r'\b(l|line)\.amountCents(\s*[<>]=?\s*0\b|\.isNegative)');

void main() {
  final read = {
    for (final file in handWrittenDartFilesIn([
      'lib/features/money',
      'packages/deskilo_invoice_model/lib',
      'packages/deskilo_accounting_interchange/lib',
    ]))
      if (scanLines([file], _sign.hasMatch) case final hits when hits.isNotEmpty)
        file.path.replaceAll(r'\', '/'): hits,
  };

  test('papers and exports ask the invoice model what a line is', () {
    final wrong = [
      for (final MapEntry(:key, :value) in read.entries)
        if (!_mayReadTheSign.containsKey(key)) ...value,
    ];
    expect(wrong, isEmpty,
        reason: 'ask `supplies`, `bookedLines` or `moneyIn` (invoice_line_cash.dart):\n${wrong.join('\n')}');
  });

  test('a file that no longer reads the sign leaves the list', () {
    expect(_mayReadTheSign.keys.where((path) => !read.containsKey(path)), isEmpty);
  });
}
