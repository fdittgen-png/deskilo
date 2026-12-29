// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's connections with businesses on another server. The reference business is connected with its coffee roaster there,
// so is its customer Atelier Lumi, which says it has moved to a server of its own, its cleaning company opened an invitation and waits for a yes, and an invitation to the customer Nordlicht is open. The other
// server is the one the Demo's Diagnostics names. Nothing goes over a network: what the other side would do is not played.
import 'package:meta/meta.dart';

import '../data/fake_remote_links.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import '../routing/demo_routing_features.dart';
import 'demo_freelancer_seed.dart' show demoAdminOf;

/// The supplier the Demo is connected with on another server.
const demoConnectedSupplierId = 'demo-supplier-coffee';

/// The supplier that waits for the yes of the Demo's reference business.
@visibleForTesting
const demoWaitingSupplierId = 'demo-supplier-cleaning';

/// The customer the Demo is connected with on another server.
const demoConnectedCustomerId = 'demo-customer-lumi';

/// The customer an invitation is open for.
@visibleForTesting
const demoInvitedCustomerId = 'demo-customer-nordlicht';

/// The other server, as the Demo's Diagnostics names it.
const _server = 'https://werkhof.example';

/// The country of the businesses there.
const demoOtherServersCountry = 'FR';

/// For how long the coffee roaster is connected, and for how long the open invitation can still be used.
const _connectedDays = 12, _invitationDaysLeft = 2;

/// Since when Atelier Lumi says it has moved.
const _movedDays = 1;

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
      business: const OtherBusiness(
        server: _server,
        name: 'Torréfaction du Port',
        country: demoOtherServersCountry,
        taxNumber: 'FR40303265045',
      ),
      agreedAt: now().subtract(const Duration(days: _connectedDays)),
    ),
    RemoteLink(
      id: 'demo-remote-lumi',
      side: RemoteSide.seller,
      partyId: demoConnectedCustomerId,
      state: RemoteLinkState.active,
      business: const OtherBusiness(
        server: _server,
        name: 'Atelier Lumi',
        country: demoOtherServersCountry,
        taxNumber: 'FR12345678901',
      ),
      agreedAt: now().subtract(const Duration(days: _connectedDays)),
      // it says it has moved; orders wait until both agreed again
      movedTo: 'https://atelier-lumi.example',
      movedSaidAt: now().subtract(const Duration(days: _movedDays)),
    ),
    const RemoteLink(
      id: 'demo-remote-cleaning',
      side: RemoteSide.buyer,
      partyId: demoWaitingSupplierId,
      state: RemoteLinkState.waitingUs,
      business: OtherBusiness(server: _server, name: 'Propre & Net', country: demoOtherServersCountry),
      seen: 'demo-cleaning-1',
    ),
  ],
  invitations: [
    OpenRemoteInvitation(
      linkId: 'demo-remote-nordlicht',
      side: RemoteSide.seller,
      partyId: demoInvitedCustomerId,
      expiresAt: now().add(const Duration(days: _invitationDaysLeft)),
    ),
  ],
);
