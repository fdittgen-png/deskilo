// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the Demo's link of a billing customer to the business it is,
// performed by its personas. Kessler Conseil's customer Lindner Beratung is
// the Berlin practice: Bruno, who owns Kessler Conseil, reads the link as
// verified; Ada, who owns the practice, reads who asked and for which
// customer. Ada makes a link code; Bruno asks with it (#4565). A new request
// tells the practice once in its inbox and the notice ends with Ada's answer. Bruno answers nothing for the practice and Ada asks
// nothing for Kessler Conseil. The link grants nothing: what Ada reads of
// Kessler Conseil is what her billing-access grant gives, link or no link.
import 'package:deskilo/core/demo/demo_finances.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart'
    show demoBillingPartyLinks, demoKesslerChiaraId, demoKesslerLindnerId, demoLindnerLinkId;
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/finance_billed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DemoFixture fixture;

  setUp(() => fixture = DemoFixture.build());

  BillingPartyLinkRepository links() => demoBillingPartyLinks(fixture);

  List<WorkspaceEvent> notices() => [
    for (final e in fixture.events.events)
      if (e.workspaceId == demoPracticeSpaceId &&
          e.type == EventType.billingPartyLinkRequested)
        e,
  ];

  Matcher refused(BillingPartyLinkRefusalKind kind) => throwsA(
    isA<BillingPartyLinkRefusal>().having((r) => r.kind, 'kind', kind),
  );

  test('Bruno reads Lindner Beratung as a verified link to the practice', () async {
    fixture.becomePersona(DemoPersona.member);
    final mine = await links().linksOf(demoFreelancerSpaceId);
    expect(mine.map((l) => l.id), contains(demoLindnerLinkId));
    final lindner = mine.singleWhere((l) => l.id == demoLindnerLinkId);
    expect(lindner.subjectId, demoKesslerLindnerId);
    expect(lindner.targetWorkspaceId, demoPracticeSpaceId);
    expect(lindner.state, BillingPartyLinkState.confirmed);
  });

  test('Ada, the practice\'s owner, reads who asked and for which customer, '
      'and nothing else of Kessler Conseil', () async {
    fixture.becomePersona(DemoPersona.owner);
    final asked = await links().askedOf(demoPracticeSpaceId);
    expect(asked.single.seller, 'Kessler Conseil');
    expect(asked.single.customer, 'Lindner Beratung');
    expect(asked.single.state, BillingPartyLinkState.confirmed);
  });

  test('a new request tells the practice once; Ada refuses and the notice '
      'ends; Bruno cannot answer for the practice', () async {
    fixture.becomePersona(DemoPersona.owner);
    final code = (await links().makeCode(demoPracticeSpaceId, 'code-chiara')).text!;
    fixture.becomePersona(DemoPersona.member);
    final before = notices().length;
    final link = await links().request(
      demoFreelancerSpaceId,
      demoKesslerChiaraId,
      code,
      'req-chiara',
    );
    await links().request(
      demoFreelancerSpaceId,
      demoKesslerChiaraId,
      code,
      'req-chiara',
    );
    expect(link.targetWorkspaceId, demoPracticeSpaceId, reason: 'the code names the practice');
    expect(notices().length, before + 1, reason: 'told once, however many tries');
    expect(notices().last.payload, {'link': link.id}, reason: 'the link only');
    await expectLater(
      links().decide(link.id, accept: true),
      refused(BillingPartyLinkRefusalKind.unknown),
    );

    fixture.becomePersona(DemoPersona.owner);
    await links().decide(link.id, accept: false);
    expect(notices().last.payload['ended'], 'refused');
    final asked = await links().askedOf(demoPracticeSpaceId);
    expect(
      asked.firstWhere((l) => l.id == link.id).state,
      BillingPartyLinkState.refused,
    );
  });

  test('Ada asks nothing for Kessler Conseil, and Bruno reads nothing asked of '
      'the practice', () async {
    fixture.becomePersona(DemoPersona.owner);
    await expectLater(
      links().request(
        demoFreelancerSpaceId,
        demoKesslerChiaraId,
        'DK000-00001',
        'req-ada',
      ),
      refused(BillingPartyLinkRefusalKind.notAllowed),
    );
    fixture.becomePersona(DemoPersona.member);
    await expectLater(
      links().askedOf(demoPracticeSpaceId),
      refused(BillingPartyLinkRefusalKind.notAllowed),
    );
    await expectLater(
      links().makeCode(demoPracticeSpaceId, 'code-bruno'),
      refused(BillingPartyLinkRefusalKind.notAllowed),
    );
  });

  test('a code of no business, the seller\'s own, a used one and a revoked one '
      'are refused alike', () async {
    fixture.becomePersona(DemoPersona.member);
    final own = (await links().makeCode(demoFreelancerSpaceId, 'code-own')).text!;
    fixture.becomePersona(DemoPersona.owner);
    final used = (await links().makeCode(demoPracticeSpaceId, 'code-used')).text!;
    final revoked = await links().makeCode(demoPracticeSpaceId, 'code-revoked');
    await links().revokeCode(revoked.code.id);
    fixture.becomePersona(DemoPersona.member);
    await links().request(demoFreelancerSpaceId, demoKesslerChiaraId, used, 'r-used');
    for (final code in ['ZZZZZ-ZZZZZ', own, used, revoked.text!]) {
      await expectLater(
        links().request(demoFreelancerSpaceId, demoKesslerChiaraId, code, 'r-$code'),
        refused(BillingPartyLinkRefusalKind.unknownBusiness),
      );
    }
  });

  test('the link grants nothing: what Ada reads of Kessler Conseil is her '
      'grant\'s, before and after the link ends', () async {
    fixture.becomePersona(DemoPersona.owner);
    List<String> read() => [
      for (final g in demoFinanceOverview(fixture).billedGroups)
        if (g.workspaceId == demoFreelancerSpaceId) g.subjectId,
    ];
    final before = read();
    expect(before, [demoKesslerLindnerId]);
    await links().revoke(demoLindnerLinkId);
    expect(read(), before);
  });
}
