// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's connections with businesses on another server: what a visitor finds, and that every step works without a network.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_remote_link_seed.dart';
import 'package:deskilo/features/money/domain/remote_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2027, 1, 12, 10);

  test('a supplier is connected, one waits for a yes, an invitation is open, and the other businesses have none', () async {
    final links = demoRemoteLinks(DemoFixture.build(), () => now);
    final home = await links.of(demoFirstSpaceId);
    expect(home.available, isTrue);
    expect(home.linkOf(demoConnectedSupplierId)!.state, RemoteLinkState.active);
    // Atelier Lumi says it has moved
    expect(home.waiting.map((l) => l.partyId), [demoConnectedCustomerId, demoWaitingSupplierId]);
    expect(home.invitationOf(demoInvitedCustomerId), isNotNull);
    final other = await links.of(demoFreelancerSpaceId);
    expect(other.links, isEmpty);
    expect(other.invitations, isEmpty);
  });

  test('agree, pause, go on, renew, end, withdraw and invite again: each works by itself', () async {
    final links = demoRemoteLinks(DemoFixture.build(), () => now);
    Future<RemoteLinks> read() => links.of(demoFirstSpaceId);
    final waiting = (await read()).waiting.singleWhere((l) => l.waitsForUs);
    await links.agree(waiting.id, waiting.toAgree.seen!);
    expect((await read()).linkOf(demoWaitingSupplierId)!.state, RemoteLinkState.active);

    await links.setState(waiting.id, RemoteLinkWish.paused);
    expect((await read()).linkOf(demoWaitingSupplierId)!.state, RemoteLinkState.pausedUs);
    await links.setState(waiting.id, RemoteLinkWish.active);
    expect((await links.renew(waiting.id, 'renew')).text, isNotNull);
    await links.setState(waiting.id, RemoteLinkWish.ended);
    expect((await read()).linkOf(demoWaitingSupplierId)!.isLive, isFalse);

    await links.withdraw((await read()).invitationOf(demoInvitedCustomerId)!.linkId);
    expect((await read()).invitationOf(demoInvitedCustomerId), isNull);
    final made = await links.invite(demoFirstSpaceId, RemoteSide.seller, demoInvitedCustomerId, 'again');
    expect(isRemoteInvitation(made.text!), isTrue);
    expect((await read()).invitationOf(demoInvitedCustomerId), isNotNull);
  });
}
