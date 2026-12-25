// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo links two businesses in both directions with the server's rules: Bruno's business asks, Ada decides for the
// practice, and the opposite link is made, asked or refused as the server would.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_business_link_seed.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoBillingPartyLinks, demoKesslerChiaraId;
import 'package:deskilo/core/demo/seed/demo_party_link_seed.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/linked_details.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DemoFixture fixture;

  setUp(() {
    fixture = DemoFixture.build();
    demoBusinessLinks(fixture);
  });

  final unknown = throwsA(
    isA<BillingPartyLinkRefusal>().having((r) => r.kind, 'kind', BillingPartyLinkRefusalKind.unknown),
  );
  final conflict = throwsA(
    isA<BillingPartyLinkRefusal>().having((r) => r.kind, 'kind', BillingPartyLinkRefusalKind.conflict),
  );

  // Bruno asks with Ada's code; Ada is signed in when it returns
  Future<String> asked() async {
    final links = demoBillingPartyLinks(fixture);
    fixture.becomePersona(DemoPersona.owner);
    final code = (await links.makeCode(demoPracticeSpaceId, 'code-pair')).text!;
    fixture.becomePersona(DemoPersona.member);
    final link = await links.request(demoFreelancerSpaceId, demoKesslerChiaraId, code, 'request-pair');
    fixture.becomePersona(DemoPersona.owner);
    return link.id;
  }

  List<WorkspaceEvent> answers(String linkId) => [
    for (final e in fixture.events.events)
      if (e.payload['answered_link'] == linkId) e,
  ];

  // the practice buys from Kessler Conseil since before the visit; without that link the opposite one can be made again
  Future<void> withoutSupplierLink() async {
    fixture.becomePersona(DemoPersona.owner);
    final parties = demoPartyLinks(fixture, fixture.stores.at(DemoSpaceKey.home).buying.suppliers);
    for (final link in await parties.linksOf(demoPracticeSpaceId, PartyLinkKind.supplier)) {
      await parties.revoke(link.id);
    }
  }

  Iterable<String> suppliers() =>
      fixture.stores.at(DemoSpaceKey.practice).buying.suppliers.suppliers.map((s) => s.name);

  test('one decision confirms both directions, and the same one again makes nothing more', () async {
    await withoutSupplierLink();
    final links = demoBillingPartyLinks(fixture);
    final id = await asked();
    final before = suppliers().length;
    final made = await links.decide(id, accept: true, mirror: const MirrorChoice.newRecord());
    expect(made.state, MirrorState.made);
    expect(suppliers().length, before + 1);
    expect(suppliers(), contains('Kessler Conseil'));
    final again = await links.decide(id, accept: true, mirror: const MirrorChoice.newRecord());
    expect((again.state, again.linkId), (MirrorState.linked, made.linkId));
    expect(suppliers().length, before + 1);

    final pair = demoBusinessLinks(fixture);
    expect((await pair.card(made.linkId!)).legalName, 'Kessler Conseil');
    final conversation = await pair.write(made.linkId!, 'About invoice 12');
    expect(await pair.write(made.linkId!, 'And invoice 13'), conversation);
    // the conversation opens from the person's messages, once, under the name of the business
    final listed = fixture.messenger.inboxRows.where((r) => r['context_id'] == conversation);
    expect(listed.single['title'], 'Kessler Conseil');

    final told = answers(id).single;
    expect((told.workspaceId, told.payload['answer']), (demoFreelancerSpaceId, 'confirmed'));
    expect(told.payload['ended'], isNotNull, reason: 'an answer waits for nobody');
  });

  test('a refusal takes no record and is told once; its link gives nothing', () async {
    final links = demoBillingPartyLinks(fixture);
    final id = await asked();
    await expectLater(links.decide(id, accept: false, mirror: const MirrorChoice.newRecord()), conflict);
    expect((await links.decide(id, accept: false)).state, MirrorState.none);
    await links.decide(id, accept: false);
    expect(answers(id).single.payload['answer'], 'refused');
    fixture.becomePersona(DemoPersona.member);
    await expectLater(demoBusinessLinks(fixture).card(id), unknown);
    await expectLater(demoBusinessLinks(fixture).write(id, 'Hello'), unknown);
  });

  test('a record of nobody is said, and the link is confirmed all the same', () async {
    final links = demoBillingPartyLinks(fixture);
    final id = await asked();
    final answer = await links.decide(id, accept: true, mirror: const MirrorChoice.record('nobody'));
    expect((answer.state, answer.reason), (MirrorState.notMade, MirrorReason.unknownRecord));
    final asks = await links.askedOf(demoPracticeSpaceId);
    expect(asks.firstWhere((l) => l.id == id).state, BillingPartyLinkState.confirmed);
  });

  // the reference business's links to its suppliers and teachers
  PartyLinkRepository parties() =>
      demoPartyLinks(fixture, fixture.stores.at(DemoSpaceKey.home).buying.suppliers);

  // the one link of Kessler Conseil's customer that is the reference business
  Future<BillingPartyLink> customerLink() async {
    fixture.becomePersona(DemoPersona.member);
    final links = await demoBillingPartyLinks(fixture).linksOf(demoFreelancerSpaceId);
    return links.singleWhere((l) => l.targetWorkspaceId == demoFirstSpaceId);
  }

  test('the reference business and Kessler Conseil hold each other, confirmed on the same days', () async {
    fixture.becomePersona(DemoPersona.owner);
    final supplier = (await parties().linksOf(demoFirstSpaceId, PartyLinkKind.supplier)).single;
    final customer = await customerLink();
    expect((supplier.targetWorkspaceId, supplier.state), (demoFreelancerSpaceId, BillingPartyLinkState.confirmed));
    expect((customer.state, customer.business), (BillingPartyLinkState.confirmed, 'Atelier du Marché'));
    expect((customer.requestedAt, customer.decidedAt), (supplier.requestedAt, supplier.decidedAt));
  });

  test('the customer record keeps an older street, and taking theirs over leaves no difference', () async {
    final link = await customerLink();
    final records = fixture.stores.at(DemoSpaceKey.freelancer).billingCustomers.of(demoFreelancerSpaceId);
    final record = records.singleWhere((c) => c.subjectId == link.subjectId);
    final card = await demoBusinessLinks(fixture).card(link.id);
    final differences = differencesOf(customerDetails(record), card);
    expect([for (final d in differences) d.detail], [LinkedDetail.street]);
    expect(differences.single.theirs, '4 place du Marché', reason: 'what the business states is untouched');
    final taken = customerWithTheirs(record, differences);
    expect((taken.street, taken.city), ('4 place du Marché', 'Pézenas'));
  });

  test('Bruno reads what Kessler Conseil rents from the reference business, with and without a charge, while the link '
      'stands', () async {
    fixture.becomePersona(DemoPersona.member);
    final pair = demoBusinessLinks(fixture);
    final rented = (await pair.rentalsOf(demoFreelancerSpaceId)).single;
    expect(rented.business, 'Atelier du Marché');
    expect([for (final r in rented.rentals) r.chargeCents], unorderedEquals([1200, null]));
    expect({for (final r in rented.rentals) r.currency}, {'EUR'});
    for (final r in rented.rentals) {
      expect(r.place, matches(RegExp(r'^[^·]+ · .+ · Seat [A-Z]$')), reason: 'the floor first, and no name of a seat');
      expect(r.until.isAfter(r.from), isTrue);
    }
    final starts = [for (final r in rented.rentals) r.from];
    expect(starts, [...starts]..sort((a, b) => b.compareTo(a)), reason: 'the latest first');

    await demoBillingPartyLinks(fixture).revoke(rented.linkId);
    expect(await pair.rentalsOf(demoFreelancerSpaceId), isEmpty);
  });

  test('one request waits for Ada: confirmed, the business that asked is among her suppliers', () async {
    fixture.becomePersona(DemoPersona.owner);
    final links = demoBillingPartyLinks(fixture);
    final waiting = [
      for (final id in [demoFirstSpaceId, demoPracticeSpaceId]) ...[
        for (final l in await links.askedOf(id))
          if (l.state == BillingPartyLinkState.requested) (id: l.id, business: id, from: l.seller, match: l.match),
        for (final l in await parties().askedOf(id))
          if (l.state == BillingPartyLinkState.requested) (id: l.id, business: id, from: l.host, match: l.match),
      ],
    ];
    expect(waiting, hasLength(1));
    final ask = waiting.single;
    expect((ask.business, ask.from, ask.match), (demoFirstSpaceId, 'Épicerie du Marché', null));
    final made = await links.decide(ask.id, accept: true, mirror: const MirrorChoice.newRecord());
    expect(made.state, MirrorState.made);
    final supplier = fixture.stores
        .at(DemoSpaceKey.home)
        .buying
        .suppliers
        .suppliers
        .singleWhere((s) => s.id == made.recordId);
    expect((supplier.name, supplier.street), ('Épicerie du Marché', '3 place du Marché'));
  });
}
