// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's connections with businesses on another server. The reference business is connected with its coffee roaster there,
// its cleaning company opened an invitation and waits for a yes, and an invitation to the customer Nordlicht is open. The other
// server is the one the Demo's Diagnostics names. Nothing goes over a network: what the other side would do is not played.
import '../../../features/money/domain/remote_link.dart';
import '../data/fake_remote_links.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import 'demo_freelancer_seed.dart' show demoAdminOf;

/// The supplier the Demo is connected with on another server.
const demoConnectedSupplierId = 'demo-supplier-coffee';

/// The supplier that waits for the yes of the Demo's reference business.
const demoWaitingSupplierId = 'demo-supplier-cleaning';

/// The customer an invitation is open for.
const demoInvitedCustomerId = 'demo-customer-nordlicht';

/// The other server, as the Demo's Diagnostics names it.
const _server = 'https://werkhof.example';

final _linksOf = Expando<FakeRemoteLinks>();

/// The connections of [fixture]'s businesses with other servers, one set for a visit; [now] is the Demo's clock.
FakeRemoteLinks demoRemoteLinks(DemoFixture fixture, DateTime Function() now) => _linksOf[fixture] ??= FakeRemoteLinks(
  now: now,
  seededFor: demoFirstSpaceId,
  isAdminOf: (workspaceId) => demoAdminOf(fixture, workspaceId),
  links: [
    RemoteLink(
      id: 'demo-remote-coffee',
      side: RemoteSide.buyer,
      partyId: demoConnectedSupplierId,
      state: RemoteLinkState.active,
      business: const OtherBusiness(server: _server, name: 'Torréfaction du Port', country: 'FR', taxNumber: 'FR40303265045'),
      agreedAt: now().subtract(const Duration(days: 12)),
    ),
    const RemoteLink(
      id: 'demo-remote-cleaning',
      side: RemoteSide.buyer,
      partyId: demoWaitingSupplierId,
      state: RemoteLinkState.waitingUs,
      business: OtherBusiness(server: _server, name: 'Propre & Net', country: 'FR'),
      seen: 'demo-cleaning-1',
    ),
  ],
  invitations: [
    OpenRemoteInvitation(
      linkId: 'demo-remote-nordlicht',
      side: RemoteSide.seller,
      partyId: demoInvitedCustomerId,
      expiresAt: now().add(const Duration(days: 2)),
    ),
  ],
);
