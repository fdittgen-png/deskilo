// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Me caches, by table. All of it is about the person, across businesses: account-scoped.
// Composed in lib/app/realtime_invalidations.dart.
import '../../../core/realtime/invalidation_registry.dart';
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
  // an answer to a linked business takes its quote or order from what waits for the person
  InvalidationContribution(
    const ['customer_quotes', 'customer_orders', 'purchase_orders'],
    [myWaitingProvider],
    scope: InvalidationScope.account,
  ),
];
