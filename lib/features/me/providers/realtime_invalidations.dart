// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Me caches, by table. All of it is about the person, across businesses: account-scoped.
// Composed in lib/app/realtime_invalidations.dart.
import '../../../core/realtime/invalidation_registry.dart';
import '../../profile/providers/profile_providers.dart' show myLeftBusinessesProvider;
import 'business_capacities_provider.dart';
import 'me_providers.dart';
import 'my_waiting_provider.dart' show myWaitingProvider;

/// Which of Me's reads show a membership or an access to invoices.
final meInvalidations = [
  InvalidationContribution(
    const ['members', 'billing_access_grants'],
    [personalWorkspaceRefsProvider, businessCapacitiesProvider],
    scope: InvalidationScope.account,
  ),
  // whoever leaves a business, or is erased in one they have left, finds their own data in step
  InvalidationContribution(const ['members'], [myLeftBusinessesProvider], scope: InvalidationScope.account),
  // an answer to a linked business takes its quote or order from what waits for the person; so does what was done for one on
  // another server, and a right that was given or taken away changes what is counted at all
  InvalidationContribution(
    const [
      'customer_quotes', 'customer_orders', 'purchase_orders', 'remote_orders', 'remote_business_links',
      'remote_link_invitations', 'members', 'workspaces',
    ],
    [myWaitingProvider],
    scope: InvalidationScope.account,
  ),
];
