// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers for an invoice of a linked business as the server does: what the entry says, who may read it, who may take
// it over and with which code it is refused, how its account stands, and where a sent invoice arrives.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_billing_customer_seed.dart' show demoKesslerCustomerId;
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoBillingPartyLinks, demoKesslerLindnerId;
import 'package:deskilo/core/demo/seed/demo_linked_invoice_seed.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/linked_invoice_delivery.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _practice = demoPracticeSpaceId, _seeded = 'demo-linked-kessler-a3';

/// The Demo as the owner of the practice sees it.
DemoFixture _owner() => DemoFixture.build()..becomePersona(DemoPersona.owner);

/// The purchase [entry] becomes, with [supplier] where the person names one.
PurchaseBillDraft _draftOf(LinkedInvoiceEntry entry, {String? supplier}) => PurchaseBillDraft.withLines(
  lines: entry.purchaseLines,
  supplierId: supplier ?? entry.document.supplierId,
  reference: entry.document.number,
  originalDate: DateTime.parse(entry.document.issueDate),
);

/// The seller's invoice that waits in the practice's [inbox], as its list has it.
Future<InboxDocument> _waiting(EInvoiceInboxRepository inbox) async =>
    (await inbox.fetchInbox(_practice)).singleWhere((d) => d.id == _seeded);

/// A refusal with the server's [code].
Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

/// Sends [invoice] from the business that issued it, as its owner; the visitor is the owner of the practice again afterwards.
Future<LinkedDeliveryState> _send(DemoFixture fixture, Invoice invoice) async {
  final seller = invoice.workspaceId;
  fixture
    ..becomePersona(seller == demoFreelancerSpaceId ? DemoPersona.member : DemoPersona.owner)
    ..space(DemoSpaceKey.of(seller)).money.invoices.add(invoice);
  final answer = await demoLinkedInvoices(
    fixture,
    workspaceId: () => seller,
    now: () => fixture.seededAt,
  ).deliver(invoice.id, 'r-${invoice.id}');
  fixture.becomePersona(DemoPersona.owner);
  return answer.state;
}

void main() {
  test("the practice's entry is the seller's invoice, of a new account", () async {
    final fixture = _owner();
    final invoice = fixture.space(DemoSpaceKey.freelancer).money.invoices.singleWhere((i) => i.number == 'KC-2026-0003');
    final inbox = fixture.stores.at(DemoSpaceKey.practice).buying.inbox;
    final listed = await _waiting(inbox);
    expect((listed.id, listed.isDelivered, listed.isFile), (_seeded, true, false));
    expect(listed.origins, {InboxOrigin.linked});
    final entry = await inbox.fetchEntry(_seeded);
    expect((entry.document.grossCents, entry.document.netCents, entry.document.taxCents), (invoice.totalCents, 9000, 1800));
    expect((entry.lines.single.text, entry.lines.single.grossCents), (invoice.lines.single.label, invoice.totalCents));
    expect((entry.linesAddUp, entry.seller), (true, 'Kessler Conseil'));
    expect(entry.document.checkReasons, isEmpty);
    expect((entry.account, entry.accountsToAsk.single.account), (LinkedAccount.first, 'FR7699934000420001234567838'));
    expect(entry.purchase, isNull);
  });

  test('whoever lacks the rights, or asks for what is not there, is told what the server tells', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
    final inbox = fixture.stores.at(DemoSpaceKey.practice).buying.inbox;
    await expectLater(inbox.fetchEntry(_seeded), _refused(DkCode.dkn01));
    fixture.becomePersona(DemoPersona.owner);
    await expectLater(inbox.fetchEntry('nothing'), _refused(DkCode.dkn01));
    final entry = await inbox.fetchEntry(_seeded);
    await expectLater(inbox.takeOver(_practice, _seeded, _draftOf(entry, supplier: 'other'), 'r'), _refused(DkCode.dkg11));
    fixture.becomePersona(DemoPersona.member);
    await expectLater(inbox.takeOver(_practice, _seeded, _draftOf(entry), 'r'), _refused(DkCode.dkn01));
    fixture.becomePersona(DemoPersona.owner);
    final rows = fixture.workspaces.workspaces;
    final at = rows.indexWhere((w) => w.id == _practice);
    rows[at] = rows[at].copyWith(featureFlags: {...rows[at].featureFlags, 'purchases': false});
    await expectLater(inbox.takeOver(_practice, _seeded, _draftOf(entry), 'r'), _refused(PgCode.featureNotSupported));
  });

  test('a rejected invoice is not taken over, and one in a rejected purchase neither', () async {
    final rejected = _owner().stores.at(DemoSpaceKey.practice).buying.inbox;
    final entry = await rejected.fetchEntry(_seeded);
    await rejected.reject(_seeded, 'not ours');
    await expectLater(rejected.takeOver(_practice, _seeded, _draftOf(entry), 'r'), _refused(DkCode.dkd01));

    final buying = _owner().stores.at(DemoSpaceKey.practice).buying;
    final taken = await buying.inbox.takeOver(_practice, _seeded, _draftOf(entry), 'r');
    await _decide(buying.purchases, taken.purchaseId, approve: false);
    await expectLater(buying.inbox.takeOver(_practice, _seeded, _draftOf(entry), 'r2'), _refused(DkCode.dkd01));
  });

  test('it is taken over once, and is decided with the approval of its purchase', () async {
    final buying = _owner().stores.at(DemoSpaceKey.practice).buying;
    final entry = await buying.inbox.fetchEntry(_seeded);
    final first = await buying.inbox.takeOver(_practice, _seeded, _draftOf(entry), 'r1');
    final second = await buying.inbox.takeOver(_practice, _seeded, _draftOf(entry), 'r2');
    expect((first.created, second), (true, (purchaseId: first.purchaseId, created: false)));
    expect((await buying.inbox.fetchEntry(_seeded)).purchase!.state, 'draft');
    expect((await _waiting(buying.inbox)).status, InboxStatus.received);
    await _decide(buying.purchases, first.purchaseId, approve: true);
    expect((await _waiting(buying.inbox)).status, InboxStatus.matched);
    expect((await buying.inbox.fetchEntry(_seeded)).purchase!.state, 'approved');
  });

  test('an account is new until an invoice with it was decided, and changed when it is another', () async {
    final fixture = _owner();
    final buying = fixture.stores.at(DemoSpaceKey.practice).buying;
    final seeded = fixture.space(DemoSpaceKey.freelancer).money.invoices.singleWhere((i) => i.id == 'kessler-a3');
    Future<LinkedAccount> accountOf(String id) async => (await buying.inbox.fetchEntry('demo-linked-$id')).account;

    expect(await _send(fixture, seeded.copyWith(id: 'k-9', number: 'KC-2026-0009')), LinkedDeliveryState.delivered);
    final taken = await buying.inbox.takeOver(_practice, _seeded, _draftOf(await buying.inbox.fetchEntry(_seeded)), 'r');
    expect(await accountOf('k-9'), LinkedAccount.first, reason: 'nothing of the seller was decided yet');
    await _decide(buying.purchases, taken.purchaseId, approve: true);
    expect(await accountOf('k-9'), LinkedAccount.same);

    final other = seeded.copyWith(
      id: 'k-10',
      number: 'KC-2026-0010',
      legalSnapshot: const {
        'payment': {'account_number': '12 34 56', 'bank_code': '20-00-00'},
      },
    );
    await _send(fixture, other);
    expect(await accountOf('k-10'), LinkedAccount.changed);
    final entry = await buying.inbox.fetchEntry('demo-linked-k-10');
    expect(entry.accounts.single, (account: '123456', bankCode: '20-00-00'));
  });

  test('a credit note names the purchase its invoice became, and the same number is to be checked', () async {
    final fixture = _owner();
    final buying = fixture.stores.at(DemoSpaceKey.practice).buying;
    final seeded = fixture.space(DemoSpaceKey.freelancer).money.invoices.singleWhere((i) => i.id == 'kessler-a3');
    final taken = await buying.inbox.takeOver(_practice, _seeded, _draftOf(await buying.inbox.fetchEntry(_seeded)), 'r');
    final line = seeded.lines.single;
    await _send(
      fixture,
      seeded.copyWith(
        id: 'k-credit',
        number: 'KC-2026-0003',
        creditOfInvoiceId: seeded.id,
        totalCents: -seeded.totalCents,
        lines: [line.copyWith(amountCents: -line.amountCents, netCents: -9000, taxCents: -1800)],
        vatTotals: [
          for (final t in seeded.vatTotals)
            InvoiceVatTotal(
              percent: t.percent,
              category: t.category,
              grossCents: -t.grossCents,
              netCents: -t.netCents,
              vatCents: -t.vatCents,
            ),
        ],
      ),
    );
    final entry = await buying.inbox.fetchEntry('demo-linked-k-credit');
    expect((entry.document.isCreditNote, entry.document.grossCents, entry.linesAddUp), (true, 10800, true));
    expect((entry.creditedNumber, entry.creditedPurchase?.id), ('KC-2026-0003', taken.purchaseId));
    expect(entry.document.checkReasons, [InboxCheck.sameNumber]);
  });

  test('without a supplier linked there, or with its purchases off, nothing arrives; sent again it arrives once', () async {
    final fixture = _owner();
    final home = fixture.money.invoices.firstWhere((i) => i.totalCents > 0 && !i.isVoided);
    expect(
      await _send(fixture, home.copyWith(id: 'h-1', number: 'H-1', memberId: demoKesslerCustomerId, workspaceId: demoFirstSpaceId)),
      LinkedDeliveryState.noLink,
      reason: 'Kessler Conseil holds the reference business as its customer, not as its supplier',
    );
    final buying = fixture.stores.at(DemoSpaceKey.practice).buying;
    final seeded = fixture.space(DemoSpaceKey.freelancer).money.invoices.singleWhere((i) => i.id == 'kessler-a3');
    expect(seeded.memberId, demoKesslerLindnerId);
    await _send(fixture, seeded);
    expect(await buying.inbox.fetchInbox(_practice), hasLength(3), reason: 'it was sent before the visit');

    final rows = fixture.workspaces.workspaces;
    final at = rows.indexWhere((w) => w.id == _practice);
    rows[at] = rows[at].copyWith(featureFlags: {...rows[at].featureFlags, 'purchases': false});
    expect(await _send(fixture, seeded.copyWith(id: 'k-9', number: 'KC-2026-0009')), LinkedDeliveryState.noPurchases);
    expect(await buying.inbox.fetchInbox(_practice), hasLength(3));
  });

  test('the invoice of the website asks which business it goes to, and its credit note follows it', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
    final money = fixture.space(DemoSpaceKey.freelancer).money;
    final website = money.invoices.singleWhere((i) => i.number == 'KC-2026-0004');
    final demo = demoLinkedInvoices(fixture, workspaceId: () => demoFreelancerSpaceId, now: () => fixture.seededAt);
    final links = confirmedLinks(await demoBillingPartyLinks(fixture).linksOf(demoFreelancerSpaceId))[website.memberId]!;
    expect(links.map((l) => l.business), ['Épicerie du Marché', 'Kontorhaus Plagwitz']);
    expect((await demo.deliveriesOf(demoFreelancerSpaceId))!.keys, isNot(contains(website.id)));

    expect((await demo.deliver(website.id, 'r-1')).state, LinkedDeliveryState.choose);
    expect(
      (await demo.deliver(website.id, 'r-1', businessId: demoSecondSpaceId)).state,
      LinkedDeliveryState.noLink,
      reason: 'the Kontorhaus does not hold Kessler Conseil as its supplier',
    );
    expect((await demo.deliver(website.id, 'r-1', businessId: demoShopSpaceId)).state, LinkedDeliveryState.delivered);
    final shop = fixture.stores.at(DemoSpaceKey.shop).buying.inbox;
    expect(shop.documents.map((d) => (d.number, d.supplierName)), contains(('KC-2026-0004', 'Kessler Conseil')));

    money.invoices.add(website.copyWith(id: 'k-credit', number: 'KC-2026-0010', creditOfInvoiceId: website.id));
    expect(await demo.deliver('k-credit', 'r-2', businessId: demoSecondSpaceId), (
      state: LinkedDeliveryState.otherBusiness,
      business: 'Épicerie du Marché',
    ));
    expect((await demo.deliver('k-credit', 'r-2')).state, LinkedDeliveryState.delivered);
    expect(shop.documents.map((d) => d.number), contains('KC-2026-0010'));
  });
}

/// Hands the purchase [id] in and decides it.
Future<void> _decide(PurchaseRepository purchases, String id, {required bool approve}) async {
  Future<int> revision() async => (await purchases.fetchDetail(_practice, id)).revision;
  await purchases.submitBill(_practice, id, await revision(), 'submit-$id');
  await purchases.decideBill(_practice, id, await revision(), approve: approve, reason: 'checked', requestId: 'decide-$id');
}
