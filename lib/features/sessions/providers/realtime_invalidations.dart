// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the sessions keep in memory, by table. Composed in lib/app/realtime_invalidations.dart.
import '../../../core/realtime/invalidation_registry.dart';
import 'session_desk_customer_providers.dart';
import 'session_holding_providers.dart';

/// A subscription opened, changed or ended shows in what its holder has and in the desk's list of customers.
final sessionsInvalidations = [
  InvalidationContribution(const ['session_subscriptions'], [memberSessionHoldingsProvider, deskCustomersProvider]),
];
