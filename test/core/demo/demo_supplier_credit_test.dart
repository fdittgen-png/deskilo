// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's credit note counts in the Demo as on the server (pgTAP 215 and 982): it lowers a held bill and ends the
// hold when the amounts agree, what a paid bill cannot take is owed by the supplier, and that settles a later bill until
// it is taken back. The bill of 793.43 and its note of 97.59 (92.50 before tax, 5.09 tax) are the server's figures.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';
const _supplier = 'sup-1';

/// The document [id] of the supplier [supplier]: [net] and [tax] on one line, a note naming [bill] as its bill.
PurchaseDetail _doc(
  String id, {
  required int net,
  required int tax,
  String? bill,
  String supplier = _supplier,
  String currency = 'EUR',
  bool note = false,
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: note ? PurchaseKind.creditNote : PurchaseKind.bill,
    state: PurchaseState.draft,
    category: '',
    reference: 'R-$id',
    currency: currency,
    grossCents: net + tax,
    originalDate: DateTime(2026, 10, 12),
    supplierId: supplier,
  ),
  revision: 1,
  lines: [PurchaseLine(lineNo: 1, description: 'Beans', grossCents: net + tax, netCents: net, taxCents: tax)],
  sources: const [],
  supplierName: 'Torre',
  originalDocumentId: bill,
);

/// The bill of 793.43 named [id].
PurchaseDetail _bill([String id = 'b1']) => _doc(id, net: 75207, tax: 4136);

/// The credit note of 97.59 named [id] on [bill].
PurchaseDetail _note({String id = 'n1', String? bill = 'b1', String supplier = _supplier, String currency = 'EUR'}) =>
    _doc(id, net: 9250, tax: 509, bill: bill, supplier: supplier, currency: currency, note: true);

/// A payment of [cents] already recorded.
SettlementAllocation _paid(int cents) => SettlementAllocation(
  id: 'paid',
  isReversal: false,
  amountCents: cents,
  method: 'bank_transfer',
  reference: '',
  paidOn: DateTime(2026, 10, 20),
);

/// A refusal [code] whose detail holds [detail].
Matcher _refused(String code, [Map<String, Object?> detail = const {}]) => throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.details == null ? const <String, Object?>{} : jsonDecode(e.details! as String), 'detail', detail),
);

void main() {
  late FakePurchaseRepository repo;

  setUp(() => repo = FakePurchaseRepository());

  /// The payable of the bill [id].
  Future<PurchaseObligation> payable(String id) async =>
      (await repo.fetchPayables(_ws)).singleWhere((r) => r.purchase.id == id).obligation;

  /// Applies the note [id].
  Future<PurchaseState> apply([String id = 'n1']) => repo.applyCreditNote(_ws, id, 1, 'apply-$id');

  /// The bill b1 with [paid] recorded, then its note applied: what the note did.
  Future<SupplierCredit> applied({int paid = 0}) async {
    repo
      ..addApprovedBill(_bill(), _supplier, payments: [if (paid > 0) _paid(paid)])
      ..add(_note());
    await apply();
    return (await repo.fetchDetail(_ws, 'n1')).credit!;
  }

  /// Uses [cents] of what the supplier owes for the note of b1 on the bill [on].
  Future<PurchaseObligation> use(
    int cents, {
    String on = 'b2',
    int? revision,
    String request = 'use-1',
    String? credit,
  }) async => repo.useSupplierCredit(
    _ws,
    SupplierCreditCommand(
      creditId: credit ?? (await repo.fetchSupplierCredits(_ws)).single.creditId!,
      obligationId: 'demo-payable-$on',
      revision: revision ?? (await payable(on)).revision,
      amountCents: cents,
      requestId: request,
    ),
  );

  group('a held bill', () {
    /// b1 held against goods accepted for [accepted] before tax, then its note applied; the holds that ended.
    Future<List<Map<String, Object?>>> held(int accepted) async {
      final ended = <Map<String, Object?>>[];
      repo
        ..varianceTolerancePercent = 0
        ..orderOfBill = ((id) => id == 'b1' ? (orderId: 'o1', acceptedCents: accepted, acceptedGrossCents: null, acceptedLines: 1, currency: 'EUR') : null)
        ..onHoldEnded = ((_, payload) => ended.add(payload))
        ..add(_bill())
        ..add(_note());
      await repo.submitBill(_ws, 'b1', 1, 's');
      await repo.decideBill(_ws, 'b1', 1, approve: true, reason: '', requestId: 'd');
      expect((await payable('b1')).state, ObligationState.held);
      await apply();
      return ended;
    }

    test('agrees by the amount with VAT only when the amount before VAT is apart by rounding', () async {
      await held(65957);
      bool agrees(int net) {
        repo.orderOfBill = (_) =>
            (orderId: 'o1', acceptedCents: net, acceptedGrossCents: 69584, acceptedLines: 1, currency: 'EUR');
        return repo.varianceOf('b1')!.agrees;
      }

      expect((agrees(65955), agrees(60000)), (true, false));
    });

    test('takes its note, and the hold ends when the amounts agree', () async {
      final ended = await held(65957);
      final o = await payable('b1');
      expect((o.state, o.remainingCents, o.hold.releaseReason), (ObligationState.open, 69584, ''));
      expect(o.creditNotes.single.appliedCents, 9759);
      expect(ended.single, {
        'purchase_id': 'b1',
        'reference': 'R-b1',
        'credit_id': 'n1',
        'credit_reference': 'R-n1',
        'amount_cents': 9759,
        'currency': 'EUR',
      });
    });

    test('stays held when they do not agree, and the note counts all the same', () async {
      final ended = await held(60000);
      final o = await payable('b1');
      expect((o.state, o.remainingCents, o.hold.expectedCents), (ObligationState.held, 69584, 60000));
      expect(ended, isEmpty);
    });
  });

  test('a paid bill: the supplier owes the whole note, and the bill stays as it is', () async {
    final c = await applied(paid: 79343);
    expect((c.appliedCents, c.owedCents, c.leftCents), (0, 9759, 9759));
    final o = await payable('b1');
    expect((o.paidCents, o.remainingCents, o.allocations.length), (79343, 0, 1));
  });

  test('a partly paid bill: 43.43 settles it and 54.16 is owed', () async {
    final c = await applied(paid: 75000);
    expect((c.appliedCents, c.owedCents, c.leftCents), (4343, 5416, 5416));
    expect((await payable('b1')).remainingCents, 0);
    final listed = (await repo.fetchSupplierCredits(_ws)).single;
    expect((listed.supplierId, listed.supplierName, listed.owedCents), (_supplier, 'Torre', 5416));
  });

  test('an open bill takes the whole note, and nothing is owed', () async {
    final c = await applied();
    expect((c.appliedCents, c.owedCents, c.usable), (9759, 0, false));
    expect(await repo.fetchSupplierCredits(_ws), isEmpty);
  });

  test('the note lowers the bill it names, not another one of the supplier with the same room', () async {
    repo
      ..addApprovedBill(_bill(), _supplier)
      ..addApprovedBill(_bill('b2'), _supplier)
      ..add(_note());
    await apply();
    expect(((await payable('b1')).remainingCents, (await payable('b2')).remainingCents), (69584, 79343));
  });

  group('a note is refused', () {
    setUp(() => repo.addApprovedBill(_bill(), _supplier));

    /// Applying [note] is refused with [code] and [detail], and it stays a draft.
    Future<void> refused(PurchaseDetail note, String code, [Map<String, Object?> detail = const {}]) async {
      repo.add(note);
      await expectLater(apply(note.summary.id), _refused(code, detail));
      expect((await repo.fetchDetail(_ws, note.summary.id)).summary.state, PurchaseState.draft);
    }

    test('without its bill', () =>
        refused(_note(bill: null), DkCode.dkg11, {'field': 'original_document_id', 'reason': 'missing'}));

    test('while its bill is not approved', () async {
      repo.add(_bill('b9'));
      await refused(_note(bill: 'b9'), DkCode.dkd01);
    });

    test('from another supplier than its bill', () =>
        refused(_note(supplier: 'sup-2'), DkCode.dkg11, {'field': 'supplier_id', 'reason': 'not_the_bills'}));

    test('in another currency than its bill', () =>
        refused(_note(currency: 'CHF'), DkCode.dkg11, {'field': 'currency', 'reason': 'not_the_bills'}));

    test('when it is larger than its bill with the notes before it', () async {
      repo.add(_note(id: 'n0'));
      await apply('n0');
      await refused(
        _doc('n1', net: 65957, tax: 3628, bill: 'b1', note: true),
        DkCode.dkg11,
        {'field': 'lines', 'reason': 'too_much', 'left_cents': 69584},
      );
    });

    test('a second time, and an answer that got lost is given again', () async {
      repo.add(_note());
      await apply();
      expect(await apply(), PurchaseState.approved);
      await expectLater(repo.applyCreditNote(_ws, 'n1', 1, 'again'), _refused(DkCode.dkd01));
      expect((await payable('b1')).remainingCents, 69584);
    });
  });

  group('what the supplier owes', () {
    setUp(() async {
      repo.addApprovedBill(_bill('b2'), _supplier);
      await applied(paid: 79343);
    });

    test('settles a later bill once, and is given back when that is undone', () async {
      final o = await use(9759);
      expect((o.remainingCents, o.allocations.single.reference), (69584, 'R-n1'));
      expect((await use(9759)).remainingCents, 69584, reason: 'the same request answers the same');
      final used = (await repo.fetchDetail(_ws, 'n1')).credit!;
      expect((used.leftCents, used.uses.single.purchaseId, used.uses.single.amountCents), (0, 'b2', 9759));
      final back = await repo.reverseAllocation(
        _ws,
        allocationId: used.uses.single.allocationId,
        revision: o.revision,
        reason: 'wrong bill',
        requestId: 'undo',
      );
      expect(back.remainingCents, 79343);
      final again = (await repo.fetchSupplierCredits(_ws)).single;
      expect((again.leftCents, again.uses.length), (9759, 0));
      expect((await use(5000, request: 'use-2')).remainingCents, 74343);
    });

    test('never makes a payable smaller by itself', () async {
      expect((await payable('b2')).remainingCents, 79343);
    });

    test('is refused in the order of the server', () async {
      await expectLater(use(1, credit: 'x'), _refused(DkCode.dkg11, {'field': 'credit', 'reason': 'unknown'}));
      await expectLater(use(1, on: 'x', revision: 1), _refused(DkCode.dkg11, {'field': 'obligation', 'reason': 'unknown'}));
      repo
        ..addApprovedBill(_doc('b3', net: 10000, tax: 0, supplier: 'sup-2', currency: 'CHF'), 'sup-2')
        ..addApprovedBill(_doc('b4', net: 10000, tax: 0, currency: 'CHF'), _supplier)
        ..addHeldBill(_doc('b5', net: 10000, tax: 0), _supplier, expectedCents: 5000);
      await expectLater(
        use(1, on: 'b3'),
        _refused(DkCode.dkg11, {'field': 'obligation', 'reason': 'another_supplier'}),
      );
      await expectLater(use(1, on: 'b4'), _refused(DkCode.dkg11, {'field': 'currency', 'reason': 'not_the_credits'}));
      await expectLater(
        use(1, on: 'b5'),
        _refused(DkCode.dkx10, {'obligation_id': 'demo-payable-b5', 'hold_reason': 'variance'}),
      );
      await expectLater(use(0, revision: 9), _refused(DkCode.dk409, {'revision': 1}));
      await expectLater(use(0), _refused(DkCode.dkg11, {'field': 'amount', 'reason': 'not_positive'}));
      await expectLater(use(9760), _refused(DkCode.dkg11, {'field': 'amount', 'reason': 'above_credit', 'left_cents': 9759}));
      repo.addApprovedBill(_doc('b6', net: 5000, tax: 0), _supplier);
      await expectLater(
        use(5001, on: 'b6'),
        _refused(DkCode.dkg11, {'field': 'amount', 'reason': 'above_remaining', 'remaining_cents': 5000}),
      );
      expect((await repo.fetchSupplierCredits(_ws)).single.leftCents, 9759);
    });
  });
}
