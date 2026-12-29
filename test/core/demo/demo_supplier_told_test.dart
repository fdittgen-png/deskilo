// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier is told of its invoices, in the Demo: what the owner of the practice sets, opens and refuses is what Bruno
// Kessler reads at his invoice, by the server's rules, and no more than that.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_supplier_told.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoBillingPartyLinks, demoLindnerLinkId;
import 'package:deskilo/core/demo/seed/demo_linked_invoice_seed.dart';
import 'package:deskilo/core/demo/seed/demo_party_link_seed.dart';
import 'package:deskilo/core/demo/seed/demo_supplier_told_seed.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/linked_invoice_delivery.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _practice = demoPracticeSpaceId, _seller = demoFreelancerSpaceId;
const _open = 'kessler-a3', _refused = 'kessler-a5';

/// The Demo as the owner of the practice, who answers its inbox of bills, sees it.
DemoFixture _owner() => DemoFixture.build()..becomePersona(DemoPersona.owner);

/// What the practice tells its suppliers, with the practice open.
FakeSupplierTold _toldOf(DemoFixture fixture) =>
    demoSupplierTold(fixture, workspaceId: () => _practice, now: () => fixture.seededAt);

/// What Bruno Kessler reads of the invoice [id] he sent.
Future<LinkedInvoiceDelivery> _read(DemoFixture fixture, String id) async => (await demoLinkedInvoices(
  fixture,
  workspaceId: () => _seller,
  now: () => fixture.seededAt,
).deliveriesOf(_seller))![id]!;

/// The practice's link with its supplier Kessler Conseil, as the page of the supplier reads it.
Future<PartyLink> _link(DemoFixture fixture) async {
  _toldOf(fixture);
  final links = demoPartyLinks(fixture, fixture.stores.at(DemoSpaceKey.home).buying.suppliers);
  return (await links.linksOf(_practice, PartyLinkKind.supplier)).singleWhere((l) => l.targetWorkspaceId == _seller);
}

/// Sends a new invoice [id] of Bruno Kessler to the practice.
Future<void> _send(DemoFixture fixture, String id) async {
  final invoices = fixture.space(DemoSpaceKey.freelancer).money.invoices;
  invoices.add(invoices.singleWhere((i) => i.id == _open).copyWith(id: id, number: 'N-$id'));
  fixture.becomePersona(DemoPersona.member);
  await demoLinkedInvoices(fixture, workspaceId: () => _seller, now: () => fixture.seededAt).deliver(id, 'r-$id');
  fixture.becomePersona(DemoPersona.owner);
}

/// A refusal with the server's [code].
Matcher _throws(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

void main() {
  test('one invoice stands refused with its reason and its day, and one was opened by nobody yet', () async {
    final fixture = _owner();
    final refused = await _read(fixture, _refused);
    final inbox = fixture.stores.at(DemoSpaceKey.practice).buying.inbox;
    final entry = inbox.documents.singleWhere((d) => d.id == 'demo-linked-$_refused');
    expect((refused.became, refused.refusedReason), (LinkedBecame.refused, entry.rejectReason));
    expect(entry.status, InboxStatus.rejected);
    expect(entry.rejectReason, isNotEmpty);
    expect(refused.refusedOn!.isAfter(refused.at), isTrue);
    expect((await _read(fixture, _open)).became, LinkedBecame.unopened);
    expect((await _link(fixture)).told, (on: true, maySet: true));
  });

  test('the same number came again with another due date: the entry says from which invoice it differs', () async {
    final inbox = _owner().stores.at(DemoSpaceKey.practice).buying.inbox;
    final copy = inbox.documents.singleWhere((d) => d.sameNumberAs != null);
    final first = inbox.documents.singleWhere((d) => d.id == 'demo-linked-$_refused');
    expect((copy.number, copy.issueDate, copy.grossCents, copy.netCents, copy.supplierId), (
      first.number,
      first.issueDate,
      first.grossCents,
      first.netCents,
      first.supplierId,
    ));
    expect(copy.sameNumberAs!.differs, {'due_date'});
    expect(copy.sameNumberAs!.dueDate, first.dueDate);
    expect(copy.dueDate, isNot(first.dueDate));
    expect(copy.status, InboxStatus.received);
    expect(copy.checkReasons, [InboxCheck.sameNumber]);
  });

  test('opened, it is handed over; refused, the seller reads the reason and the day', () async {
    final fixture = _owner();
    final told = _toldOf(fixture);
    await fixture.stores.at(DemoSpaceKey.practice).buying.inbox.fetchEntry('demo-linked-$_open');
    expect((await _read(fixture, _open)).became, LinkedBecame.handedOver);
    expect(await told.readsRefusal('demo-linked-$_open'), isTrue);
    expect(await told.refuse('demo-linked-$_open', ' Not ordered ', supplierReads: true), isTrue);
    final read = await _read(fixture, _open);
    final day = fixture.seededAt;
    expect((read.became, read.refusedReason), (LinkedBecame.refused, 'Not ordered'));
    expect(read.refusedOn, DateTime(day.year, day.month, day.day));
    await expectLater(told.refuse('demo-linked-$_open', 'again', supplierReads: false), _throws(DkCode.dkd01));
  });

  test('off, an invoice reads "handed over" whether it is new, opened or refused', () async {
    final fixture = _owner();
    final told = _toldOf(fixture);
    await told.setTold(_practice, (await _link(fixture)).id, 'r-1', on: false);
    expect((await _link(fixture)).told?.on, isFalse);
    for (final id in ['new', 'opened', 'no']) {
      await _send(fixture, id);
    }
    expect(await told.readsRefusal('demo-linked-opened'), isFalse);
    expect(await told.refuse('demo-linked-no', 'Not ordered', supplierReads: false), isTrue);
    for (final id in [_open, 'new', 'opened', 'no']) {
      final read = await _read(fixture, id);
      expect((read.became, read.refusedOn, read.refusedReason), (LinkedBecame.handedOver, null, ''), reason: id);
    }
    expect((await _read(fixture, _refused)).became, LinkedBecame.refused, reason: 'what was told stays');

    // on again it tells nothing of before
    final link = (await _link(fixture)).id;
    told.now = () => fixture.seededAt.add(const Duration(hours: 1));
    await told.setTold(_practice, link, 'r-2', on: true);
    for (final id in [_open, 'new', 'opened', 'no']) {
      expect((await _read(fixture, id)).became, LinkedBecame.handedOver, reason: id);
    }
  });

  test('what the supplier reads has changed since the person was told: nothing is refused', () async {
    final fixture = _owner();
    final told = _toldOf(fixture);
    expect(await told.readsRefusal('demo-linked-$_open'), isTrue);
    await told.setTold(_practice, (await _link(fixture)).id, 'r-1', on: false);
    await expectLater(told.refuse('demo-linked-$_open', 'Not ordered', supplierReads: true), completion(isFalse));
    final inbox = fixture.stores.at(DemoSpaceKey.practice).buying.inbox;
    expect(inbox.documents.singleWhere((d) => d.id == 'demo-linked-$_open').status, InboxStatus.received);
  });

  test('once the link has ended nothing new is told, and what was told stays', () async {
    final fixture = _owner();
    final told = _toldOf(fixture);
    await demoBillingPartyLinks(fixture).revoke(demoLindnerLinkId);
    expect(await told.readsRefusal('demo-linked-$_open'), isFalse);
    expect(await told.refuse('demo-linked-$_open', 'Not ordered', supplierReads: false), isTrue);
    expect((await _read(fixture, _open)).became, LinkedBecame.handedOver);
    expect((await _read(fixture, _refused)).became, LinkedBecame.refused);
  });

  test('whoever does not answer the inbox of bills neither sets it nor refuses', () async {
    final fixture = _owner();
    final told = _toldOf(fixture);
    final link = (await _link(fixture)).id;
    await expectLater(told.setTold(_practice, 'nothing', 'r', on: true), _throws(DkCode.dkq01));
    fixture.becomePersona(DemoPersona.member);
    await expectLater(told.setTold(_practice, link, 'r', on: false), _throws(DkCode.dkn01));
    await expectLater(told.readsRefusal('demo-linked-$_open'), _throws(DkCode.dkn01));
    await expectLater(told.refuse('demo-linked-$_open', 'no', supplierReads: true), _throws(DkCode.dkn01));
    expect((await _read(fixture, _open)).became, LinkedBecame.unopened);
  });
}
