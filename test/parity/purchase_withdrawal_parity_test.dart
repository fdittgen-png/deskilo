// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app's posting rules against compute_postings, for a bill the app wrote that gave way to the supplier's invoice: the
// figures are those of 1366_teacher_invoice_replaces_bill.sql, EUR 100 without VAT, then an invoice of EUR 100 and EUR 20.
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo/features/money/domain/posting_rules_purchases.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'parity_golden.dart';

/// The roles a bill moves, each with its account.
const _codes = {
  BookRole.suppliers: ('401', AccountType.liability),
  BookRole.expenses: ('606', AccountType.expense),
  BookRole.vatInput: ('44566', AccountType.asset),
};

/// A chart with one account per role of [_codes].
PostingBook _book() => PostingBook(
  accounts: [
    for (final (code, type) in _codes.values)
      BookAccount(
        id: 'acc-$code',
        workspaceId: 'ws',
        issuerSiteId: 'site',
        code: code,
        name: code,
        type: type,
        isPosting: true,
        origin: AccountOrigin.manual,
        revision: 1,
      ),
  ],
  mappings: [
    for (final MapEntry(key: role, value: (code, _)) in _codes.entries)
      BookMapping(
        id: role.wire,
        workspaceId: 'ws',
        issuerSiteId: 'site',
        role: role,
        accountId: 'acc-$code',
        effectiveFrom: DateTime(2020),
        revision: 1,
      ),
  ],
  issuerSiteId: 'site',
);

/// What withdrew the bill, as purchase_detail_v1 answers it for the bill and for the document that withdraws it.
const _withdrawal = {
  'id': 'withdrawal',
  'date': '2026-10-20',
  'bill_id': 'bill',
  'invoice_id': 'invoice',
  'invoice_reference': 'RE-7',
};

/// A document as purchase_detail_v1 answers it, with one line of EUR 100 and [tax].
PurchaseDetail _doc(String id, String kind, String day, String reference, {int tax = 0, bool withdrawn = false}) =>
    PurchaseDetail.fromJson({
      'id': id,
      'kind': kind,
      'state': 'approved',
      'category': 'fees',
      'original_reference': reference,
      'original_date': day,
      'received_on': day,
      'currency': 'EUR',
      'revision': 1,
      'sources': const <Object>[],
      'obligations': [
        if (kind == 'bill')
          {
            'id': 'payable-$id',
            'purchase_id': id,
            'creditor_kind': 'supplier',
            'creditor_id': 'teacher',
            'amount_cents': 10000 + tax,
            'currency': 'EUR',
            'state': 'open',
            'applied_cents': withdrawn ? 10000 : 0,
            'remaining_cents': withdrawn ? 0 : 10000 + tax,
            'paid_cents': 0,
            'revision': 1,
            'allocations': const <Object>[],
          },
      ],
      if (kind == 'credit_note') 'original_document_id': 'bill',
      if (withdrawn) 'withdrawal': _withdrawal,
      'lines': [
        {
          'line_no': 1,
          'description': 'Lessons',
          'net_cents': 10000,
          'tax_cents': tax,
          'gross_cents': 10000 + tax,
          if (tax != 0) 'tax_rate_percent': 20,
          'recoverable_tax_cents': tax,
          'recognition_kind': 'operating',
        },
      ],
    });

/// A document as accounting_source_snapshot_v1 sends it: the approved ones only, so it says neither the state nor the payable.
Map<String, Object?> _sourceRow(String id, String kind) => {
  'id': id,
  'kind': kind,
  'original_reference': kind == 'bill' ? 'FEE-1' : 'RE-7',
  'original_date': '2026-10-20',
  'booked_on': '2026-10-20',
  'currency': 'EUR',
  'category': 'fees',
  'original_document_id': kind == 'bill' ? null : 'bill',
  'withdrawal': _withdrawal,
  'lines': const [
    {'line_no': 1, 'description': 'Lessons', 'net_cents': 10000, 'tax_cents': 0, 'gross_cents': 10000, 'recognition_kind': 'operating'},
  ],
};

void main() {
  test('the entry built from what the accounting source sends has the kind of compute_postings', () {
    final withdrawing = PurchaseDetail.fromJson({
      ..._sourceRow('withdrawal', 'credit_note'),
      'state': 'approved',
      'revision': 1,
      'sources': const <Object>[],
      'obligations': const <Object>[],
    });
    final postings = purchasePostingsOf(purchases: [withdrawing], book: _book(), groupOf: (p) => 'standard');
    expect(postings.single.kind, PostingKind.supplierBillWithdrawn);
  });

  test('a bill that gave way, its withdrawal and the invoice are booked as compute_postings books them', () {
    final postings = purchasePostingsOf(
      purchases: [
        _doc('bill', 'bill', '2026-10-01', 'FEE-1', withdrawn: true),
        _doc('withdrawal', 'credit_note', '2026-10-20', 'RE-7', withdrawn: true),
        _doc('invoice', 'bill', '2026-10-18', 'RE-7', tax: 2000),
      ],
      book: _book(),
      groupOf: (p) => 'standard',
    );
    final withdrawal = postings.singleWhere((p) => p.documentId == 'withdrawal');
    expect(withdrawal.kind, PostingKind.supplierBillWithdrawn);
    // the supplier is owed the invoice alone, and its VAT is the only input tax
    int net(BookRole role) => [
      for (final p in postings)
        for (final l in p.lines)
          if (l.role == role) l.debit.minor - l.credit.minor,
    ].fold<int>(0, (a, b) => a + b);
    expect((net(BookRole.suppliers), net(BookRole.vatInput), net(BookRole.expenses)), (-12000, 2000, 10000));
    expectParity(
      dir: 'test/parity/golden/purchase_withdrawal',
      text: {
        'postings.txt': [
          for (final p in postings)
            [
              p.kind.wire,
              p.date.toIso8601String().substring(0, 10),
              p.documentNumber,
              for (final l in p.lines) '${l.role.wire} ${l.accountCode} ${l.debit.minor} ${l.credit.minor}',
            ].join(' | '),
          '',
        ].join('\n'),
      },
    );
  });
}
