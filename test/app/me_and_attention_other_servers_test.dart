// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What waits of businesses on other servers is named by What needs you of the business and by Me. Both ask the same right for
// the same thing and lead to the same page.
import 'package:deskilo/app/attention_sources/people_attention_sources.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/features/me/domain/my_waiting.dart';
import 'package:deskilo/features/me/presentation/me_needs_businesses.dart' show otherServersAddress;
import 'package:deskilo/features/money/domain/remote_link.dart';
import 'package:deskilo/features/money/domain/remote_order.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';

final _now = DateTime.utc(2026, 12, 3, 9);

/// A connection of one [side] whose last message did not arrive.
RemoteLink _link(RemoteSide side) => RemoteLink(
  id: 'l-${side.name}',
  side: side,
  partyId: 'party-${side.name}',
  state: RemoteLinkState.active,
  business: const OtherBusiness(server: 'https://b.example', name: 'Werkhof'),
  attention: RemoteLinkTrouble.values.first,
  attentionAt: _now,
);

/// An order of one [side] that has to be looked at.
RemoteOrder _order(RemoteSide side) => RemoteOrder(
  id: 'o-${side.name}',
  side: side,
  state: RemoteOrderState.check,
  sentAt: _now,
  documentId: 'doc-${side.name}',
);

void main() {
  test('the same right and the same page for each part and side', () async {
    final container = ProviderContainer(
      overrides: standardTestOverrides(
        remoteLinks: FakeRemoteLinks(now: () => _now, links: [for (final side in RemoteSide.values) _link(side)]),
        remoteOrders: FakeRemoteOrders(now: () => _now, orders: [for (final side in RemoteSide.values) _order(side)]),
      ),
    );
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    // the right of each source, with the pages its lines lead to
    final lines = FutureProvider.autoDispose(
      (ref) async => {
        for (final source in peopleAttentionSources)
          if (source.id.startsWith('otherServer'))
            for (final line in await source.lines(ref)) (source.permissions.single, line.route),
      },
      name: 'lines',
    );
    container.listen(lines, (_, _) {});
    String? me(OtherServersPart part, OtherServersSide side, String record) =>
        otherServersAddress(OtherServersWaiting(part: part, count: 1, side: side, record: record));
    expect(await container.read(lines.future), {
      (WorkspacePermission.managePurchases, me(OtherServersPart.messages, OtherServersSide.buyer, 'party-buyer')),
      (WorkspacePermission.manageBillingCustomers, me(OtherServersPart.messages, OtherServersSide.seller, 'party-seller')),
      (WorkspacePermission.managePurchases, me(OtherServersPart.orders, OtherServersSide.buyer, 'doc-buyer')),
      (WorkspacePermission.issueInvoices, me(OtherServersPart.orders, OtherServersSide.seller, 'doc-seller')),
    });
  });
}
