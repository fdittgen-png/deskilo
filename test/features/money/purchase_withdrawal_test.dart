// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bill the app wrote that gave way to the supplier's invoice: what the list, the pages and the payables say of the bill and
// of the document that withdraws it, read from what the server answers.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_status.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_bill_state.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_labels.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_payables.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

/// What withdrew the bill, as the server answers it.
const _withdrawal = {
  'id': 'withdrawal',
  'date': '2026-10-20',
  'bill_id': 'bill',
  'invoice_id': 'invoice',
  'invoice_reference': 'RE-7',
};

/// A row of purchase_documents as the list reads it; [mark] is what the row says of the withdrawal.
Map<String, Object?> _row(String id, String kind, String reference, [Map<String, Object?> mark = const {}]) => {
  'id': id,
  'kind': kind,
  'state': 'approved',
  'category': 'fees',
  'original_reference': reference,
  'original_date': '2026-10-20',
  'received_on': '2026-10-20',
  'currency': 'EUR',
  ...mark,
};

/// The payable of the withdrawn bill, settled by the document that withdraws it.
const _payable = {
  'id': 'payable',
  'purchase_id': 'bill',
  'creditor_kind': 'supplier',
  'creditor_id': 'teacher',
  'amount_cents': 10000,
  'currency': 'EUR',
  'state': 'open',
  'applied_cents': 10000,
  'remaining_cents': 0,
  'paid_cents': 0,
  'revision': 2,
  'allocations': [
    {'id': 'a', 'kind': 'credit', 'amount_cents': 10000},
  ],
  'credit_notes': <Object>[],
  'withdrawal': _withdrawal,
};

void main() {
  final en = AppLocalizationsEn();
  const words = 'Withdrawn: replaced by invoice RE-7';

  /// The state of [doc] as its page and the list say it.
  String stateOf(PurchaseSummary doc, [List<PurchaseObligation>? claims]) =>
      billStateText(en, AppFormat.fallback, billStateOf(doc, claims), currency: 'EUR', doc: doc);

  test('the list names a withdrawn bill and its withdrawal, and neither is a credit note', () {
    final listed = purchasesWithWithdrawals([
      PurchaseSummary.fromRow(
        _row('withdrawal', 'credit_note', 'RE-7', {'gives_way_to': 'invoice', 'original_document_id': 'bill'}),
      ),
      PurchaseSummary.fromRow(_row('invoice', 'bill', 'RE-7')),
      PurchaseSummary.fromRow(_row('bill', 'bill', 'FEE-1')),
      PurchaseSummary.fromRow(_row('note', 'credit_note', 'CN-1', {'gives_way_to': null, 'original_document_id': 'other'})),
    ]);
    final (withdrawal, invoice, bill, note) = (listed[0], listed[1], listed[2], listed[3]);
    expect((withdrawal.withdraws, withdrawal.withdrawn, withdrawal.isCreditNote), (true, false, false));
    expect((bill.withdraws, bill.withdrawn, bill.isCreditNote), (false, true, false));
    expect((invoice.withdrawal, note.withdrawal, note.isCreditNote), (null, null, true));
    expect(bill.withdrawal?.invoiceId, 'invoice');
    expect((stateOf(bill), stateOf(withdrawal)), (words, words));
    expect(purchaseDocumentLabel(en, withdrawal), 'Withdrawal of a bill');
    expect(purchaseNumberTitle(en, withdrawal), isNot(contains(en.purchasesKindCreditNote)));
    expect(purchaseDocumentLabel(en, note), en.purchasesKindCreditNote);
    expect(stateOf(note), en.supplierCreditNoteStateApplied);
  });

  test('the detail of both documents says it from the answer of the server', () {
    Map<String, Object?> detail(String id, String kind) => {
      ..._row(id, kind, 'RE-7'),
      'revision': 1,
      'lines': const <Object>[],
      'sources': const <Object>[],
      'obligations': id == 'bill' ? const [_payable] : const <Object>[],
      'withdrawal': _withdrawal,
    };
    final bill = PurchaseDetail.fromJson(detail('bill', 'bill'));
    final withdrawal = PurchaseDetail.fromJson(detail('withdrawal', 'credit_note'));
    expect((bill.summary.withdrawn, withdrawal.summary.withdraws), (true, true));
    expect((stateOf(bill.summary, bill.obligations), stateOf(withdrawal.summary)), (words, words));
    expect((bill.listed.withdrawn, withdrawal.listed.withdraws), (true, true));
  });

  test('the payable says it too, and no payment is offered on it', () {
    final claim = PurchaseObligation.fromJson(_payable);
    expect(claimStatusLabel(en, claim, AppFormat.fallback), words);
    expect((claim.payable, claim.releasable), (false, false));
  });

  test('an invoice without a number is still named as what took the place', () {
    final doc = PurchaseSummary.fromRow({
      ..._row('bill', 'bill', 'FEE-1'),
      'withdrawal': {..._withdrawal, 'invoice_reference': ''},
    });
    expect(stateOf(doc), 'Withdrawn: replaced by an invoice');
  });
}
