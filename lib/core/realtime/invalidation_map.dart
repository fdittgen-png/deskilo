// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

/// What one table invalidates (#577). The map itself lives in
/// lib/app/realtime_invalidations.dart (#2495): it names the providers of
/// many features, so it belongs where they are composed.
class TableInvalidation {
  TableInvalidation(this.providers, {this.bustsPlanCache = false});

  /// The providers whose caches render rows of this table.
  final List<ProviderOrFamily> providers;

  /// Whether the floor-plan DISK cache must be busted too (#572 — a
  /// members change can be this user's approval, which widens what RLS
  /// lets them read; everything fetched under the old horizon is stale).
  final bool bustsPlanCache;
}

/// Emitted by the sync layer instead of a table name when events may
/// have been MISSED (channel re-joined after an error, app resumed):
/// the receiver refreshes every mapped table instead of one, and what a
/// feature declared for this signal itself: caches no single table may
/// refresh, which must still not outlive changes nobody heard of.
const kResyncSignal = '*';


/// What a resync reads again at once: the tables the live feed reports on.
/// What no feed reports on goes by its age instead (#5851, old_reads.dart).
const mappedTables = [
  'reservations',
  'members',
  'workspaces',
  'workspace_clocks',
  'closure_days',
  'profiles',
  'levels',
  'member_notes',
  'conversations',
  'conversation_participants',
  'events',
  'ledger_entries',
  'invoices',
  'services',
  'fee_bands',
  'packages',
  'validation_policies',
  'accessories',
];

/// The tables a booking/decision/money mutation touches server-side —
/// what a screen invalidates after ITS OWN write (#111: the tab shell
/// keeps every screen alive, so a mutation on one tab must refresh the
/// others or they stay frozen pre-mutation).
///
/// Not `members`: a booking changes no membership, and the members table
/// also invalidates this user's member row and the whole plan (levels,
/// plan, target names), so listing it here cost four round trips after
/// every booking.
const bookingMutationTables = [
  'reservations',
  'events',
  'ledger_entries',
];

/// What a DECISION on a pending event invalidates, read by
/// invalidateDecisionData: the booking tables, and `members`, because
/// accepting a request to join makes its person a member, so the members
/// list and "What needs you" refresh with the decision (the Demo has no
/// realtime feed to do it for them).
const decisionMutationTables = [
  ...bookingMutationTables,
  'members',
];
