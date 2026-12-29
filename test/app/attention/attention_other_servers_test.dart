// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a connection with a business on another server needs from this side stands under What needs you: an agreement for
// those who can give it, a message that did not arrive for all who keep the supplier or the customer. Each line leads there.
import 'package:deskilo/app/attention_sources/people_attention_sources.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/features/money/providers/remote_link_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _notArrived = DateTime.utc(2026, 11, 28);
const _werkhof = OtherBusiness(server: 'https://werkhof.example', name: 'Werkhof');

const _house = Workspace(
  id: 'w',
  name: 'House',
  inviteCode: 'x',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
);

/// A supplier that waits for a yes, a customer with new keys and a lost message, and a connection that needs nothing.
final _links = [
  const RemoteLink(id: 'a', side: RemoteSide.buyer, partyId: 's-1', state: RemoteLinkState.waitingUs, business: _werkhof),
  RemoteLink(
    id: 'b',
    side: RemoteSide.seller,
    partyId: 'c-1',
    state: RemoteLinkState.active,
    business: _werkhof,
    renewal: const RemoteRenewal(waitsForUs: true, business: _werkhof, seen: 'x'),
    attention: RemoteLinkTrouble.undelivered,
    attentionAt: _notArrived,
  ),
  const RemoteLink(id: 'c', side: RemoteSide.buyer, partyId: 's-2', state: RemoteLinkState.active, business: _werkhof),
];

void main() {
  /// The lines of this one source.
  Future<List<Attention>> lines({required bool mayAgree, bool on = true, Set<WorkspacePermission> held = const {
      WorkspacePermission.managePurchases,
      WorkspacePermission.manageBillingCustomers,
    }}) async {
    final container = ProviderContainer(overrides: [
      remoteLinkRepositoryProvider.overrideWithValue(
        FakeRemoteLinks(now: () => DateTime.utc(2026, 12), mayAgree: mayAgree, links: _links),
      ),
      currentWorkspaceProvider.overrideWith((ref) async => _house),
      attentionSourcesProvider.overrideWithValue([for (final s in peopleAttentionSources) if (s.id.startsWith('otherServer')) s]),
      enabledFeaturesSyncProvider.overrideWithValue({if (on) WorkspaceFeature.businessesOnOtherServers}),
      myPermissionsProvider.overrideWithValue(held),
    ]);
    addTearDown(container.dispose);
    container.listen(attentionProvider, (_, _) {});
    return container.read(attentionProvider.future);
  }

  test('an agreement, new keys and a lost message are one line each, and lead to the supplier or the customer', () async {
    final all = await lines(mayAgree: true);
    expect({for (final l in all) (l.action, l.route)}, {
      (AttentionAction.agreeToOtherServer, '/money/suppliers/s-1'),
      (AttentionAction.agreeToOtherServer, '/money/customers?customer=c-1'),
      (AttentionAction.checkOtherServerMessage, '/money/customers?customer=c-1'),
    });
    expect(all, hasLength(3));
    expect(all.singleWhere((l) => l.action == AttentionAction.checkOtherServerMessage).waitingSince, _notArrived);
  });

  test('who cannot agree is not asked to, and still reads that a message did not arrive', () async {
    expect([for (final l in await lines(mayAgree: false)) l.action], [AttentionAction.checkOtherServerMessage]);
  });

  test('who keeps only one of the two lists is told of that one', () async {
    final buyers = await lines(mayAgree: true, held: const {WorkspacePermission.managePurchases});
    expect([for (final l in buyers) l.route], ['/money/suppliers/s-1']);
    final sellers = await lines(mayAgree: true, held: const {WorkspacePermission.manageBillingCustomers});
    expect({for (final l in sellers) l.route}, {'/money/customers?customer=c-1'});
  });

  test('nothing with the function off, and nothing without the right to the suppliers or the customers', () async {
    expect(await lines(mayAgree: true, on: false), isEmpty);
    expect(await lines(mayAgree: true, held: const {WorkspacePermission.manageMembers}), isEmpty);
  });
}
