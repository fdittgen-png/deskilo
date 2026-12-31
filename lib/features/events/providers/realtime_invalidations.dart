// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2495 — what the events feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart.
import '../../../core/realtime/invalidation_registry.dart';
import 'asked_half_days_provider.dart';
import 'event_providers.dart';

final eventsInvalidations = [
  InvalidationContribution(
    const ['events'],
    [eventsProvider, eventDecisionsProvider, myPendingEventCountProvider, decisionOverviewProvider, askedHalfDaysProvider],
  ),
  // #3099 (PERF-2) — a decision changes the decisions, not the feed: the
  // 100-row events page (and the sweep before it) stays cached, and the
  // decisions derived from it are read again.
  InvalidationContribution(
    const ['event_decisions'],
    [eventDecisionsProvider, myPendingEventCountProvider, decisionOverviewProvider],
  ),
  InvalidationContribution(
    const ['validation_policies'],
    [validationPoliciesProvider, decisionOverviewProvider],
  ),
  // somebody who joins, leaves or gets a role changes who can decide a waiting request
  InvalidationContribution(const ['members'], [decisionOverviewProvider]),
];
