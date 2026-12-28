// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a credit note in every language of the app: each reason of the
// list, own words as written, a sentence of its own for each refusal, and the
// line its document prints.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/credit_note_check.dart';
import 'package:deskilo/features/money/domain/invoice_national_mentions.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/presentation/invoicing/credit_note_words.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Every refusal the server names for a credit note and its payout.
const _refusals = [
  Refusal(code: DkCode.dki03),
  Refusal(code: DkCode.dkb02, details: 'refund_amount'),
  Refusal(code: DkCode.dkb02, details: 'refund_way'),
  Refusal(code: DkCode.dkb02, details: 'refund_day_future'),
  Refusal(code: DkCode.dkb02, details: 'refund_day_before'),
  Refusal(code: DkCode.dki06),
  Refusal(code: DkCode.dki11),
  Refusal(code: DkCode.dk409),
  Refusal(code: DkCode.dkn01),
  Refusal(code: DkCode.dki01, details: 'approval_required'),
  Refusal(code: DkCode.dki01, details: 'goods'),
  Refusal(code: DkCode.dki01, details: 'goods_place'),
  Refusal(code: DkCode.dki01, details: 'reason_too_long'),
  Refusal(code: DkCode.dki01, details: 'invoice_feature_disabled'),
  Refusal(code: DkCode.dki01, details: 'line_1_quantity_over'),
  Refusal(code: DkCode.dki01, details: 'deposit_line'),
  Refusal(code: DkCode.dki01, details: 'deposit_deducted:F-0044'),
  Refusal(code: DkCode.dkb08, message: 'this payment is dated inside a closed period of the books'),
];

/// A credit note, or with no [creditOf] a document that credits nothing.
Invoice _note(String reason, {String? creditOf = 'i'}) => Invoice(
  id: 'cn',
  workspaceId: 'ws-1',
  memberId: 'exemple',
  number: 'CN-1',
  issuedAt: DateTime(2026, 12, 2),
  title: '',
  lines: const [],
  totalCents: -1200,
  currency: 'EUR',
  memberName: 'SASU Exemple',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
  source: 'standalone',
  creditOfInvoiceId: creditOf,
  correctionReason: reason,
);

/// The mentions the printed document of [note] carries, or null.
Object? _printed(AppLocalizations l, Invoice note) => invoiceReportData(
  reportStringsOf(l, formatLocale: l.localeName),
  note,
  reference: ActiveTaxReference.current,
  proforma: false,
  copy: false,
)['special_mentions'];

void main() {
  setUpAll(initializeDateFormatting);

  for (final language in ['en', 'de', 'fr', 'es', 'it']) {
    final l = lookupAppLocalizations(Locale(language));

    test('each refusal has a sentence of its own in $language', () {
      final said = {for (final r in _refusals) creditNoteRefusalText(l, r)};
      expect(said, hasLength(_refusals.length));
      expect(said, isNot(contains(causeUnknown(l, l.invoiceCreditNoteRefusedOther))));
    });

    test('a refusal without a name says that its cause is not known in $language', () {
      expect(
        creditNoteRefusalText(l, const Refusal(code: 'XX999', message: 'of a newer server')),
        causeUnknown(l, l.invoiceCreditNoteRefusedOther),
      );
    });

    test('a credit note prints its reason in words in $language', () {
      for (final r in CreditNoteReason.values) {
        final printed = '${_printed(l, _note(r.wire))}';
        expect(printed, startsWith(l.creditReasonPrinted(creditNoteReasonName(l, r))));
        expect(printed, isNot(contains(r.wire)));
      }
      expect(_printed(l, _note('Two too many')), startsWith(l.creditReasonPrinted('Two too many')));
    });
  }

  test('a document without a reason, or that credits no invoice, prints as before', () {
    final l = lookupAppLocalizations(const Locale('en'));
    final plain = _printed(l, _note(''));
    expect(_printed(l, _note('R1', creditOf: null)), plain);
    expect(documentReasonLine(const ReportStrings(), _note('')), isEmpty);
  });
}
