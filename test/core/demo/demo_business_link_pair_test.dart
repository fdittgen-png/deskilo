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
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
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

  Iterable<String> suppliers() =>
      fixture.stores.at(DemoSpaceKey.practice).buying.suppliers.suppliers.map((s) => s.name);

  test('one decision confirms both directions, and the same one again makes nothing more', () async {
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
}
