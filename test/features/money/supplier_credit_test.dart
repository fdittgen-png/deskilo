// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server says about an applied credit note is read on the page of the note, on the payable of its bill and in
// the list of what suppliers owe; a server that does not say it yet reads as "no credit".
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter_test/flutter_test.dart';

/// The note of 97.59 on a bill that still owed 43.43, as `purchase_credit_note_json` sends it once 20.00 were used.
const Map<String, Object?> _credit = {
  'purchase_id': 'n1',
  'reference': 'AV-7',
  'bill_id': 'b1',
  'currency': 'EUR',
  'applied_cents': 4343,
  'supplier_credit_id': 'c1',
  'owed_cents': 5416,
  'left_cents': 3416,
  'uses': [
    {
      'allocation_id': 'a9',
      'obligation_id': 'o2',
      'purchase_id': 'b2',
      'reference': 'F-9',
      'amount_cents': 2000,
      'used_on': '2026-11-03',
    },
  ],
};

/// The page of the credit note as the server sends it, with [more] keys.
Map<String, Object?> _detail(Map<String, Object?> more) => {
  'id': 'n1',
  'kind': 'credit_note',
  'state': 'approved',
  'category': '',
  'original_reference': 'AV-7',
  'currency': 'EUR',
  'revision': 2,
  'lines': <Object?>[],
  'sources': <Object?>[],
  'obligations': <Object?>[],
  ...more,
};

/// A payable with one allocation, as the server sends it, with [more] keys and [allocation] keys.
Map<String, Object?> _payable(Map<String, Object?> more, [Map<String, Object?> allocation = const {}]) => {
  'id': 'o2',
  'purchase_id': 'b2',
  'creditor_kind': 'supplier',
  'creditor_id': 's1',
  'amount_cents': 10000,
  'currency': 'EUR',
  'state': 'open',
  'applied_cents': 0,
  'remaining_cents': 8000,
  'paid_cents': 2000,
  'revision': 2,
  'allocations': [
    {'id': 'a9', 'kind': 'credit', 'amount_cents': 2000, 'method': 'credit', 'reference': 'AV-7', ...allocation},
  ],
  ...more,
};

void main() {
  test('the page of a note says what it settled, what the supplier owes and what used it', () {
    final d = PurchaseDetail.fromJson(_detail({'credit': _credit}));
    final c = d.credit!;
    expect((c.appliedCents, c.owedCents, c.leftCents, c.creditId, c.usable), (4343, 5416, 3416, 'c1', true));
    expect(d.originalDocumentId, 'b1');
    final u = c.uses.single;
    expect((u.allocationId, u.obligationId, u.purchaseId, u.reference), ('a9', 'o2', 'b2', 'F-9'));
    expect((u.amountCents, u.usedOn), (2000, DateTime(2026, 11, 3)));
  });

  test('a payable lists the notes of its bill, and a use of a credit can be taken back', () {
    final o = PurchaseObligation.fromJson(_payable({'credit_notes': [_credit]}, {'supplier_credit_id': 'c1'}));
    expect(o.creditNotes.single.reference, 'AV-7');
    final a = o.allocations.single;
    expect((a.isCredit, a.supplierCreditId, a.reversible), (true, 'c1', true));
  });

  test('a note that went to its own bill whole leaves nothing to use', () {
    final c = SupplierCredit.fromJson({..._credit, 'supplier_credit_id': null, 'owed_cents': 0, 'left_cents': 0, 'uses': <Object?>[]});
    expect((c.usable, c.owedCents, c.uses.length), (false, 0, 0));
  });

  test('the list names the supplier', () {
    final c = SupplierCredit.fromJson({..._credit, 'supplier_id': 's1', 'supplier_name': 'Net & Clair'});
    expect((c.supplierId, c.supplierName), ('s1', 'Net & Clair'));
  });

  test('a server that does not send these fields reads as no credit', () {
    final d = PurchaseDetail.fromJson(_detail(const {}));
    expect((d.credit, d.originalDocumentId), (null, null));
    expect(PurchaseDetail.fromJson(_detail({'credit': null})).credit, isNull);
    final o = PurchaseObligation.fromJson(_payable(const {}));
    expect(o.creditNotes, isEmpty);
    expect((o.allocations.single.supplierCreditId, o.allocations.single.reversible), (null, false));
  });
}
