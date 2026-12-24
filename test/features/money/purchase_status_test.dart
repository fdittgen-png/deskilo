// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2577 C2 — approval, settlement and qualification of a purchase are three
// answers, never one: the issue's cleaning receipt of 1.20 is approved and
// owed, then settled by the credit on the member's account (never "paid");
// a document nobody is owed anything for says so.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_status.dart';
import 'package:flutter_test/flutter_test.dart';

PurchaseDetail _detail({
  PurchaseState state = PurchaseState.approved,
  List<PurchaseObligation> owed = const [],
  List<PurchaseLine>? lines,
  bool legacy = false,
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: 'p-1',
    kind: PurchaseKind.memberReceipt,
    state: state,
    category: 'Cleaning',
    reference: '',
    currency: 'EUR',
    grossCents: 120,
    legacy: legacy,
  ),
  revision: 1,
  lines:
      lines ??
      const [
        PurchaseLine(
          lineNo: 1,
          description: 'Cleaning',
          grossCents: 120,
          netCents: 100,
          taxCents: 20,
          recoverableTaxCents: 20,
          recognitionKind: 'operating',
        ),
      ],
  sources: const [],
  obligations: owed,
);

PurchaseObligation _owed(int remaining) => PurchaseObligation(
  id: 'o-1',
  purchaseId: 'p-1',
  creditorKind: CreditorKind.member,
  creditorId: 'm-1',
  amountCents: 120,
  currency: 'EUR',
  appliedCents: 120 - remaining,
  remainingCents: remaining,
);

void main() {
  test('#5002 a receipt waiting for a decision is owed once approved, never "nothing owed"; a rejected one owes nothing',
      () {
    final s = purchaseStatusOf(
      _detail(state: PurchaseState.pending, owed: [_owed(120)]),
    );
    expect(s.approval, PurchaseApproval.waiting);
    expect(s.settlement, PurchaseSettlement.owedOnceApproved);
    expect(
      purchaseStatusOf(_detail(state: PurchaseState.rejected, owed: [_owed(120)])).settlement,
      PurchaseSettlement.nothingOwed,
    );
  });

  test('approved and owed: unpaid, then partly, then settled — never '
      '"paid" because the member was credited', () {
    expect(
      purchaseStatusOf(_detail(owed: [_owed(120)])).settlement,
      PurchaseSettlement.unpaid,
    );
    expect(
      purchaseStatusOf(_detail(owed: [_owed(20)])).settlement,
      PurchaseSettlement.partlySettled,
    );
    expect(
      purchaseStatusOf(_detail(owed: [_owed(0)])).settlement,
      PurchaseSettlement.settled,
    );
    expect(
      purchaseStatusOf(_detail()).settlement,
      PurchaseSettlement.nothingOwed,
      reason: 'the space paid at once: nobody is owed',
    );
  });

  test('qualification: unverified, then an unclassified line, then an '
      'unstated recoverable share, else qualified', () {
    expect(
      purchaseStatusOf(_detail()).qualification,
      PurchaseQualification.qualified,
    );
    expect(
      purchaseStatusOf(_detail(legacy: true)).qualification,
      PurchaseQualification.unverified,
    );
    expect(
      purchaseStatusOf(
        _detail(
          lines: const [
            PurchaseLine(lineNo: 1, description: 'Box', grossCents: 120),
          ],
        ),
      ).qualification,
      PurchaseQualification.needsReview,
    );
    expect(
      purchaseStatusOf(
        _detail(
          lines: const [
            PurchaseLine(
              lineNo: 1,
              description: 'Cleaning',
              grossCents: 120,
              netCents: 100,
              taxCents: 20,
              recognitionKind: 'operating',
            ),
          ],
        ),
      ).qualification,
      PurchaseQualification.taxNotQualified,
    );
  });

  // #3730 — a state from a newer server.
  group('a state this app does not know', () {
    test('is read as unknown with its text, never as a draft', () {
      final summary = PurchaseSummary.fromRow({
        'id': 'p-9',
        'kind': 'bill',
        'state': 'future_disputed',
      });
      expect(summary.state, PurchaseState.unknown);
      expect(summary.stateWire, 'future_disputed');
      expect(PurchaseState.of('unknown'), PurchaseState.unknown);
      expect(PurchaseState.of('draft'), PurchaseState.draft);
    });

    test('offers no decision, and owes what the server listed', () {
      final s = purchaseStatusOf(
        _detail(state: PurchaseState.unknown, owed: [_owed(120)]),
      );
      expect(s.approval, PurchaseApproval.unknown);
      expect(s.settlement, PurchaseSettlement.unpaid,
          reason: 'never "nothing owed" on a guess');
    });
  });

  group('one state of a supplier bill', () {
    PurchaseSummary bill(PurchaseState state, {PurchaseKind kind = PurchaseKind.bill}) =>
        PurchaseSummary(id: 'b-1', kind: kind, state: state, category: '', reference: 'INV-1', currency: 'EUR', grossCents: 1000);
    PurchaseObligation owes(
      int left, {
      ObligationState state = ObligationState.open,
      ObligationHold hold = const ObligationHold(),
      List<SettlementAllocation> taken = const [],
      List<SupplierCredit> notes = const [],
    }) => PurchaseObligation(
      id: 'o-1',
      purchaseId: 'b-1',
      creditorKind: CreditorKind.supplier,
      creditorId: 's-1',
      amountCents: 1000,
      currency: 'EUR',
      appliedCents: 1000 - left,
      remainingCents: left,
      state: state,
      hold: hold,
      allocations: taken,
      creditNotes: notes,
      dueOn: DateTime(2026, 6, 30),
    );
    SettlementAllocation took(String id, int cents, {bool credit = false, bool reversal = false, bool reversed = false, DateTime? on}) =>
        SettlementAllocation(
          id: id,
          isReversal: reversal,
          isCredit: credit,
          amountCents: cents,
          method: 'bank_transfer',
          reference: '',
          paidOn: on,
          reversed: reversed,
        );

    test('a draft and a rejected bill owe nothing, whatever is listed', () {
      final draft = billStateOf(bill(PurchaseState.draft), [owes(1000)]);
      expect(draft.kind, BillStateKind.draft);
      expect(draft.leftCents, isNull);
      expect(billStateOf(bill(PurchaseState.rejected), const []).kind, BillStateKind.rejected);
      expect(billStateOf(bill(PurchaseState.cancelled), const []).kind, BillStateKind.cancelled);
      expect(billStateOf(bill(PurchaseState.unknown), const []).kind, BillStateKind.unknown);
    });

    test('a bill waiting for approval names who can approve as the server said it', () {
      const waits = (who: ['Ana'], more: 1);
      final s = billStateOf(bill(PurchaseState.pending), const [], waits: waits);
      expect(s.kind, BillStateKind.waiting);
      expect(s.waits, waits);
      expect(s.leftCents, isNull);
      expect(billStateOf(bill(PurchaseState.pending), const []).waits, isNull, reason: 'not asked, not guessed');
    });

    test('a held bill says what was accepted and what would be owed', () {
      final s = billStateOf(bill(PurchaseState.approved), [
        owes(1000, state: ObligationState.held, hold: const ObligationHold(reason: ObligationHold.variance, expectedCents: 700)),
      ]);
      expect(s.kind, BillStateKind.onHold);
      expect(s.expectedCents, 700);
      expect(s.leftCents, 1000);
    });

    test('a bill to pay says what is left and when; a partly paid one stays to pay', () {
      final s = billStateOf(bill(PurchaseState.approved), [owes(1000)]);
      expect((s.kind, s.leftCents, s.partly, s.dueOn), (BillStateKind.toPay, 1000, false, DateTime(2026, 6, 30)));
      final partly = billStateOf(bill(PurchaseState.approved), [owes(400, taken: [took('a', 600)])]);
      expect((partly.kind, partly.leftCents, partly.partly), (BillStateKind.toPay, 400, true));
    });

    test('a paid bill names the day of the last payment that still stands', () {
      final s = billStateOf(bill(PurchaseState.approved), [
        owes(0, taken: [
          took('c', 300, credit: true),
          took('x', 700, reversed: true, on: DateTime(2026, 6, 20)),
          took('r', -700, reversal: true, on: DateTime(2026, 6, 21)),
          took('a', 700, on: DateTime(2026, 6, 12)),
        ]),
      ]);
      expect((s.kind, s.paidOn, s.supplierOwesCents), (BillStateKind.paid, DateTime(2026, 6, 12), 0));
    });

    test('a bill whose rest a credit note took is settled by credit, and names what the supplier owes', () {
      final s = billStateOf(bill(PurchaseState.approved), [
        owes(0, taken: [took('a', 700, on: DateTime(2026, 6, 12)), took('c', 300, credit: true)]),
      ]);
      expect((s.kind, s.supplierOwesCents), (BillStateKind.settledByCredit, 0));
      final more = billStateOf(bill(PurchaseState.approved), [
        owes(0, taken: [took('a', 1000)], notes: const [
          SupplierCredit(purchaseId: 'n', reference: 'CN-1', billId: 'b-1', currency: 'EUR', appliedCents: 0, owedCents: 250, leftCents: 250),
        ]),
      ]);
      expect((more.kind, more.supplierOwesCents), (BillStateKind.settledByCredit, 250));
    });

    test('an approved bill whose payable was not read is only approved', () {
      expect(billStateOf(bill(PurchaseState.approved), null).kind, BillStateKind.approved);
      expect(billStateOf(bill(PurchaseState.approved), const []).kind, BillStateKind.approved);
    });

    test('a credit note and a member receipt keep words of their own', () {
      for (final kind in [PurchaseKind.creditNote, PurchaseKind.memberReceipt]) {
        expect(billStateOf(bill(PurchaseState.approved, kind: kind), [owes(0)]).kind, BillStateKind.otherDocument);
      }
    });
  });
}
