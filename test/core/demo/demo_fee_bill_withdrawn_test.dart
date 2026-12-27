// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A teacher's invoice takes the place of the approved bill in the Demo as on the server: the bill is turned round by a
// document of the app's own, nothing is owed by it, and the lists and figures name the withdrawal for what it is. Then who may
// do it, and the bills that stay.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/vendor_kpi_repository.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_fees.dart';
import 'package:deskilo/core/demo/seed/demo_studio_given_by.dart';
import 'package:deskilo/features/money/domain/purchase_tax_repository.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'demo_studio_fees_kit.dart';

const _approver = {...feeDesk, WorkspacePermission.approveExpenses};

/// The studio, its fees as its owner holding [held] reads them, and an invoice of Emil's over [invoiced] captured by somebody
/// else.
class _Case {
  _Case._(this.fixture, this.fees, this.statement, this.invoice);

  static Future<_Case> open({
    Set<WorkspacePermission> held = _approver,
    int invoiced = 17540,
    bool own = false,
    bool alone = false,
  }) async {
    final fixture = feeStudio();
    final me = fixture.activeMemberId;
    final purchases = fixture.stores.at(DemoSpaceKey.studio).buying.purchases
      ..decisionFacts = (_) async => (
        people: [
          (id: me, name: 'Ada', rights: {'approveExpenses', 'managePurchases', 'recordOutgoingPayments'}),
          if (!alone) (id: 'bea', name: 'Bea', rights: {'approveExpenses'}),
        ],
        limitUnits: 100,
        checkerUnits: 0,
        settingsOn: true,
        testSide: false,
        practises: false,
        now: demoSeedNow,
      );
    final id = await studioInvoice(fixture, demoStudioEmilSupplier.id, 'EB-12', invoiced);
    if (!own) purchases.billMaker[id] = 'bea';
    final fees = await studioFeesAs(fixture, me, held);
    final all = await fees.statements(demoStudioSpaceId, day: demoStudioFeeMonth(demoSeedNow));
    return _Case._(fixture, fees, all.of(demoStudioEmilSupplier.id)!, id);
  }

  final DemoFixture fixture;
  final SessionFeePort fees;
  final SessionFeeStatement statement;
  final String invoice;

  FakePurchaseRepository get purchases => fixture.stores.at(DemoSpaceKey.studio).buying.purchases;

  Future<FeeAnswer> link({int? accept, String request = 'link'}) => fees.linkInvoice(
    demoStudioSpaceId,
    statementId: statement.id,
    purchaseId: invoice,
    requestId: request,
    acceptDifferenceMinor: accept,
  );

  Future<PurchaseDetail> read(String id) => purchases.fetchDetail(demoStudioSpaceId, id);

  /// What the documents and what is owed are, to say that a refusal wrote nothing.
  Future<String> books() async => [
    for (final p in await purchases.fetchPurchases(demoStudioSpaceId)) '${p.id} ${p.state.name}',
    '${await studioOwes(fixture)}',
  ].join('; ');

  /// Refused with [code] and [detail], and nothing written.
  Future<void> expectRefused(String code, String detail) async {
    final before = await books();
    await expectLater(
      link(),
      throwsA(isA<PostgrestException>().having((e) => '${e.code} ${e.details}', 'refusal', allOf(startsWith(code), contains(detail)))),
    );
    expect(await books(), before);
  }

  /// Pays [cents] of the bill the studio wrote.
  Future<void> pay(int cents) async {
    final o = (await read(demoStudioFeeBillId)).obligations.single;
    await purchases.recordReimbursement(
      demoStudioSpaceId,
      ReimbursementCommand(
        requestId: 'pay',
        obligationId: o.id,
        revision: o.revision,
        amountCents: cents,
        creditorKind: CreditorKind.supplier,
        paidOn: demoSeedNow,
      ),
    );
  }
}

void main() {
  test('the bill is turned round by a document of its own, which both sides name, and the invoice is not owed yet', () async {
    final c = await _Case.open();
    final answer = (await c.link()).statement;
    expect((answer.document!.purchaseId, answer.invoice!.purchaseId, answer.generated), (c.invoice, c.invoice, false));
    expect(await studioOwes(c.fixture), {demoStudioFeeBillId: 0});

    final bill = await c.read(demoStudioFeeBillId);
    final by = bill.summary.withdrawal!;
    expect((bill.summary.state, bill.summary.withdrawn, bill.summary.withdraws), (PurchaseState.approved, true, false));
    expect((by.billId, by.invoiceId, by.invoiceReference, by.date), (demoStudioFeeBillId, c.invoice, 'EB-12', demoDateOf(c.purchases.clock())));
    expect(bill.creditNotes, isEmpty, reason: 'nobody gave a credit note');
    final owed = bill.obligations.single;
    expect((owed.remainingCents, owed.creditNotes.length, owed.withdrawal?.id), (0, 0, by.id));

    final turned = await c.read(by.id);
    expect((turned.summary.kind, turned.summary.state, turned.originalDocumentId), (PurchaseKind.creditNote, PurchaseState.approved, demoStudioFeeBillId));
    expect((turned.summary.withdraws, turned.summary.isCreditNote, turned.summary.reference), (true, false, 'EB-12'));
    expect([for (final l in turned.lines) (l.description, l.grossCents)], [for (final l in bill.lines) (l.description, l.grossCents)]);
    expect((await c.read(c.invoice)).summary.state, PurchaseState.draft);

    final listed = (await c.purchases.fetchPurchases(demoStudioSpaceId)).where((p) => p.withdrawal != null);
    expect({for (final p in listed) p.id}, {by.id, demoStudioFeeBillId});

    // the same request again answers the same, and withdraws nothing twice
    final books = await c.books();
    await c.link();
    expect(await c.books(), books);
  });

  test('the figures about suppliers count the cost back, and neither a credit note nor a bill to pay', () async {
    final c = await _Case.open();
    Future<(int, int, int?, int?, int)> figures() async {
      final q = await DemoVendorKpiRepository(purchases: c.purchases, now: demoSeedNow, currency: 'GBP')
          .quality(demoStudioSpaceId, fromMonth: '2026-01', toMonth: '2026-12');
      return (q.documents, q.creditNotes, q.costMinor, q.creditedMinor, q.cohorts.values.fold(0, (n, f) => n + f.count));
    }

    final before = await figures();
    await c.link();
    expect(await figures(), (before.$1, before.$2, before.$3! - 17540, before.$4, before.$5 - 1));
  });

  test('another amount is asked about first, and nothing is withdrawn before the answer', () async {
    final c = await _Case.open(invoiced: 18000);
    final before = await c.books();
    expect((await c.link()).difference!.differenceMinor, 460);
    expect(await c.books(), before);
    final taken = (await c.link(accept: 460, request: 'again')).statement;
    expect((taken.document!.purchaseId, taken.acceptedDifferenceMinor), (c.invoice, 460));
    expect(await studioOwes(c.fixture), {demoStudioFeeBillId: 0});
  });

  test('it takes the right to approve expenses', () async {
    await (await _Case.open(held: feeDesk)).expectRefused(DkCode.dko18, 'withdrawal_right');
  });

  test('for an invoice one captured oneself somebody else does it, who is named', () async {
    await (await _Case.open(own: true)).expectRefused(DkCode.dkx11, 'Bea');
  });

  test('who is alone does it, and the document says so', () async {
    final c = await _Case.open(own: true, alone: true);
    await c.link();
    final by = (await c.read(demoStudioFeeBillId)).summary.withdrawal!;
    final decision = (await c.purchases.decision(demoStudioSpaceId, by.id)).history.single;
    expect((decision.what, decision.amountCents, decision.currency), ('bill_withdrawn', 17540, 'GBP'));
  });

  test('a bill that is paid in part or in full stays', () async {
    final part = await _Case.open(invoiced: 18000);
    await part.pay(5000);
    await part.expectRefused(DkCode.dko18, 'approved_other_amount');
    final whole = await _Case.open();
    await whole.pay(17540);
    final kept = (await whole.link()).statement;
    expect((kept.document!.purchaseId, kept.invoice!.purchaseId), (demoStudioFeeBillId, whole.invoice));
    expect((await whole.read(demoStudioFeeBillId)).summary.withdrawal, isNull);
    expect((await whole.read(whole.invoice)).summary.state, PurchaseState.cancelled);
  });

  test('no tax is stated on either side of a withdrawal', () async {
    final c = await _Case.open();
    await c.link();
    final by = (await c.read(demoStudioFeeBillId)).summary.withdrawal!;
    for (final id in [demoStudioFeeBillId, by.id]) {
      await expectLater(
        c.purchases.taxes.stateTax(demoStudioSpaceId, id, lines: const [], originalDate: demoSeedNow, requestId: 'tax-$id'),
        throwsA(isA<PurchaseTaxRefused>().having((e) => e.why, 'why', PurchaseTaxRefusal.notApproved)),
      );
    }
  });
}
