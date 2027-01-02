// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — THE table -> cached-providers registry (#577), composed where the
// features are. Each feature declares the providers of its own that cache a
// table (`<feature>/providers/realtime_invalidations.dart`); core/realtime
// knows the tables, the contribution shape and how a batch is applied. Both
// freshness paths (realtime events and a screen's own mutation) read this
// one registry through core's `invalidationLookupProvider`, so it cannot
// drift against itself. Anything not listed still refetches on the next
// natural invalidation; a new cached provider is declared by its feature.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/misc.dart' show Override, ProviderOrFamily;

import '../core/realtime/invalidation_map.dart';
import '../core/realtime/invalidation_registry.dart';
import '../core/realtime/realtime_sync.dart' show realtimeTables;
import '../core/realtime/realtime_wiring.dart';
import '../features/calendar/providers/realtime_invalidations.dart';
import '../features/events/providers/realtime_invalidations.dart';
import '../features/me/providers/realtime_invalidations.dart';
import '../features/members/providers/client_record_providers.dart' show clientRecordProvider, clientRecordsOfProvider;
import '../features/members/providers/realtime_invalidations.dart';
import '../features/money/providers/billing_customer_providers.dart';
import '../features/money/providers/book_profile_providers.dart' show bookChartProvider;
import '../features/money/providers/customer_address_providers.dart';
import '../features/money/providers/customer_contact_providers.dart';
import '../features/money/providers/customer_vat_number_providers.dart';
import '../features/money/providers/invoice_book_providers.dart' show invoiceMatchesProvider;
import '../features/money/providers/money_catalogue_providers.dart' show vatRatesProvider;
import '../features/money/providers/period_check_providers.dart' show periodCheckChangeProvider;
import '../features/money/providers/purchase_providers.dart' show payablesProvider, purchasesProvider, toPayProvider;
import '../features/money/providers/realtime_invalidations.dart';
import '../features/plan/providers/floor_plan_providers.dart';
import '../features/plan/providers/realtime_invalidations.dart';
import '../features/projects/providers/member_time_providers.dart';
import '../features/projects/providers/project_providers.dart';
import '../features/projects/providers/realtime_invalidations.dart';
import '../features/reservations/providers/realtime_invalidations.dart';
import '../features/sessions/providers/realtime_invalidations.dart';
import '../features/stock/providers/realtime_invalidations.dart';
import '../features/take_on/providers/realtime_invalidations.dart';
import '../features/workspace/providers/realtime_invalidations.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'project_places/standing_bookings.dart';
import 'record_joining/record_joining_providers.dart';

/// Puts the registry, the plan-cache bust and the active workspace in a
/// scope's overrides (main.dart, the demo container, the test helper).
final List<Override> realtimeWiringFromApp = [
  invalidationLookupProvider.overrideWithValue(invalidationFor),
  // #2564 O5 — the workspace target's feed runs on the selected workspace's
  // client; the account target's on the personal home's (core's default).
  realtimeWorkspaceClientProvider.overrideWith(
    (ref) => ref.watch(selectedWorkspaceClientProvider),
  ),
  realtimeWorkspaceIdProvider.overrideWith(currentWorkspaceId),
  planCacheBusterProvider.overrideWith(
    (ref) => ref.read(floorPlanRepositoryProvider).invalidateCache,
  ),
];

/// Every feature's declarations, composed. The one registry of the app.
@visibleForTesting
final InvalidationRegistry realtimeInvalidationRegistry = InvalidationRegistry([
  ...calendarInvalidations,
  ...eventsInvalidations,
  ...meInvalidations,
  ...membersInvalidations,
  ...moneyInvalidations,
  ...planInvalidations,
  ...projectsInvalidations,
  // an event shows how far its booking is, and a booking without an event is offered to the projects
  InvalidationContribution(
    const ['reservations', 'project_entries'],
    [standingBookingsProvider, projectWorkProvider, memberTimeProvider],
  ),
  ...reservationsInvalidations,
  // what is kept with a record goes with it when two records are joined, and comes back when they are separated
  InvalidationContribution(const [recordJoiningsTable], [
    openRecordJoiningsProvider,
    recordJoinPreviewProvider,
    billingCustomersProvider,
    customerAddressesProvider,
    customerContactsProvider,
    customerVatNumbersProvider,
  ]),
  ...sessionsInvalidations,
  ...stockInvalidations,
  ...takeOnInvalidations,
  ...workspaceInvalidations,
]);

/// #5851 -- read again only when somebody asks, or saves: the server writes down who reads a client's records, and a finished
/// check of a period runs again at this sign.
@visibleForTesting
final Set<ProviderOrFamily> readsOnlyWhenAsked = {clientRecordsOfProvider, clientRecordProvider, periodCheckChangeProvider};

/// The reads the live feed reaches in part only: an expense comes with its event and a new customer with their member row,
/// but a bill somebody corrects and an address somebody changes come with nothing. So they go by their age as well.
@visibleForTesting
final Set<ProviderOrFamily> readsFedInPart = {
  purchasesProvider,
  payablesProvider,
  toPayProvider,
  billingCustomersProvider,
  billingCustomersWithOneTimeProvider,
  billingCustomersAsSentProvider,
};

/// The reads of the tables no feed reports on, or not always: they are as new as their last reading, so they go by their age.
final Set<ProviderOrFamily> readsWithoutFeed = {
  ...{for (final table in realtimeInvalidationRegistry.tables) ...invalidationFor(table).providers}.difference({
    for (final table in [...realtimeTables, ...mappedTables, kResyncSignal]) ...invalidationFor(table).providers,
    ...readsOnlyWhenAsked,
  }),
  ...readsFedInPart,
};

/// #5851 -- those of [readsWithoutFeed] that the pages of the invoices, the payments, the VAT and the books work their figures
/// out from.
final Set<ProviderOrFamily> steadyReads = {invoiceMatchesProvider, vatRatesProvider, bookChartProvider};

/// What [table] invalidates on the single active-workspace channel, which
/// today applies every scope; a target-narrowed lookup is
/// [InvalidationRegistry.lookup] with `scopes`.
@visibleForTesting
TableInvalidation invalidationFor(
  String table, {
  Set<InvalidationScope>? scopes,
}) => scopes == null
    ? realtimeInvalidationRegistry.lookup(table)
    : realtimeInvalidationRegistry.lookup(table, scopes: scopes);
