// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/read_to_end.dart';
import '../../../core/data/sweep_throttle.dart';
import '../../../core/realtime/invalidation_map.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/settings/active_settings.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_event_repository.dart';
import '../domain/event_decision.dart';
import '../domain/event_repository.dart';
import '../domain/validation_policy.dart';
import '../domain/workspace_event.dart';
import 'decided_here_provider.dart';

// #3587 — a decision on an event, for the screens that already read events
// through these providers (the invoice page confirms a declared payment).
export '../application/decide_event.dart' show answerEvent, decideEvent, decideEventAndRead, declineWordsUnknown, withdrawEvent;
export 'waiting_bookings.dart' show spacesNeedApprovalProvider, waitingBookingIdsProvider;

part 'event_providers.g.dart';

/// One event and the decisions taken on it, in the order they happened.
class EventTrail {
  const EventTrail({this.event, this.decisions = const []});

  final WorkspaceEvent? event;
  final List<EventDecision> decisions;
}


const _sweepKey = 'messaging.inbox_sweep_interval_seconds';

/// #3099 — how long a workspace's timeout sweep stays fresh. The registry
/// default stands while the settings load, or on a server without the key.
final _inboxSweepIntervalProvider = Provider<Duration>((ref) {
  final settings = ref.watch(activeSettingsProvider);
  return Duration(
    seconds: settings != null && settings.definitions.containsKey(_sweepKey)
        ? settings.read<int>(_sweepKey)
        : SettingDefaults.messagingInboxSweepIntervalSeconds,
  );
});

@Riverpod(keepAlive: true)
EventRepository eventRepository(Ref ref) => SupabaseEventRepository(
      ref.watch(selectedWorkspaceClientProvider),
      // #3099 — read at each sweep, never watched: a settings change must
      // not rebuild the repository (and lose the throttle's memory).
      sweeps: SweepThrottle(
        clock: ref.watch(realClockProvider),
        interval: () => ref.read(_inboxSweepIntervalProvider),
        waits: (id) => ref.read(waitsToBeLetInProvider(id)),
      ),
    );

/// The active workspace's event feed, newest first (server-scoped by role).
@riverpod
Future<List<WorkspaceEvent>> events(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap. A `ref.watch` on
  // the far side of an await throws outright if the provider was
  // disposed while the future was in flight, and it is a dependency
  // registration in any case: the right place for it is before there is
  // anything to be disposed during.
  final repository = ref.watch(eventRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return repository.fetchEvents(workspaceId);
}

/// A month ('YYYY-MM') of a business.
typedef BusinessMonth = ({String workspaceId, String period});

/// The half days, all requests together, that the person looking asked for in a month and that still wait for a
/// decision, however long ago they were asked for.
final askedHalfDaysProvider = FutureProvider.autoDispose.family<int, BusinessMonth>((ref, month) async {
  final repository = ref.watch(eventRepositoryProvider);
  final me = await ref.watch(myMemberProvider.future);
  if (me == null) return 0; // who is no member asked for nothing
  return repository.fetchWaitingHalfDays(month.workspaceId, memberId: me.id, period: month.period);
}, name: 'askedHalfDaysProvider');

/// Per-validator audit trail for the visible feed, keyed by event id
/// (#130). Derived from [events], so invalidating the feed refreshes it.
@riverpod
Future<Map<String, List<EventDecision>>> eventDecisions(Ref ref) async {
  final repository = ref.watch(eventRepositoryProvider);
  final eventsAnswer = ref.watch(eventsProvider.future)..ignore();
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  final all = await eventsAnswer;
  if (all.isEmpty) return const {};
  return repository.fetchDecisions(workspaceId, [for (final e in all) e.id]);
}

/// #841 — the ordered decision trail of ONE event, by id, for the
/// document that raised it. The feed only carries the newest hundred
/// events, so an invoice released last quarter is not in it; this reads
/// the event and its decisions directly instead.
@riverpod
Future<EventTrail> eventTrail(Ref ref, String eventId) async {
  // #1218 — THE one the device reported. A trail is opened from a sheet
  // and is disposed the moment the sheet closes, so the workspace
  // future was regularly still in flight when the Ref went away, and
  // the `ref.watch` that used to sit here threw "Cannot use the Ref of
  // eventTrailProvider after it has been disposed" instead of loading.
  final repository = ref.watch(eventRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null || eventId.isEmpty) return const EventTrail();
  final event = await repository.fetchEvent(eventId);
  if (event == null) return const EventTrail();
  final decisions = await repository.fetchDecisions(workspaceId, [eventId]);
  return EventTrail(event: event, decisions: decisions[eventId] ?? const []);
}

/// The workspace's quorum rules (#130); empty = pre-quorum behavior.
@riverpod
Future<List<ValidationPolicy>> validationPolicies(Ref ref) async {
  final repository = ref.watch(eventRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return repository.fetchValidationPolicies(workspaceId);
}

/// The pending events awaiting MY decision — the bell badge, the
/// app-icon badge and the notification mirror (#432) all derive from
/// this one list. Same decider rule as the pending cards (#107, #130).
@riverpod
Future<List<WorkspaceEvent>> myPendingEvents(Ref ref) => readToEnd(ref, () async {
    ref.watch(decidedHereProvider);
    final decided = ref.read(decidedHereProvider.notifier);
    final member = await ref.watch(myMemberProvider.future);
    if (member == null) return const [];
    final policies = await ref.watch(validationPoliciesProvider.future);
    final decisions = await ref.watch(eventDecisionsProvider.future);
    final all = await ref.watch(eventsProvider.future);
    // only an owner with a waiting request of their own can be alone with it: nobody else asks the server
    final alone = mayDecideAlone(member, all)
        ? (await ref.watch(decisionOverviewProvider.future)).alone
        : const <String>{};
    return [
      for (final e in eventsAwaitingDecisionBy(member, all, policies: policies, decisions: decisions, alone: alone))
        // decided here, and the lists do not show it yet
        if (!decided.holds(e.id, all, decisions)) e,
    ];
  });

/// For whom each waiting request of the feed waits, and which ones only whoever asked can decide. The server is asked
/// only while something waits.
@riverpod
Future<DecisionOverview> decisionOverview(Ref ref) => readToEnd(ref, () async {
    final repository = ref.watch(eventRepositoryProvider);
    final workspace = await ref.watch(currentWorkspaceProvider.future);
    if (workspace == null) return const DecisionOverview();
    final all = await ref.watch(eventsProvider.future);
    if (!all.any((e) => e.isPending)) return const DecisionOverview();
    return repository.fetchDecisionOverview(workspace.id);
  });

/// How many pending events await MY decision — drives the Events tab
/// badge.
@riverpod
Future<int> myPendingEventCount(Ref ref) async =>
    (await ref.watch(myPendingEventsProvider.future)).length;

/// Invalidates every provider that renders bookings or their event trail.
/// The tab shell keeps all screens alive, so a mutation on one tab must
/// invalidate the others' caches or they stay frozen pre-mutation (#111).
/// Decisions refresh too: with a quorum an event may STAY pending after my
/// accept, and only the fresh decision row moves it off my pending pile.
/// The bill refreshes as well: confirming a payment/expense/service charge
/// posts a ledger entry, so statement + ledger must refetch (#134).
///
/// #577 — the provider sets come from the SAME table → providers map the
/// realtime invalidator uses, so the local and remote freshness paths
/// cannot drift apart again.
///
/// Called after a booking, a cancellation or a money action. It leaves the
/// members alone; a decision that can admit a member calls
/// [invalidateDecisionData].
void invalidateBookingData(WidgetRef ref) =>
    unawaited(savedTo(ref, bookingMutationTables));

/// Invalidates what a decision on a pending event can change: the booking
/// data, and the members, because an accepted join makes its person a
/// member. Called by decideEvent, decideEventAndRead and the events feed's
/// pull to refresh. A booking calls [invalidateBookingData] instead: the
/// members also drive the plan, and re-reading it after every booking is
/// four wasted round trips.
void invalidateDecisionData(WidgetRef ref) =>
    unawaited(savedTo(ref, decisionMutationTables));

// #4294 -- what the lines of the feed name: the members (as before) and whatever the features that
// raise their own notices add through a SEAM (the app wires it, as for the purchase orders' stock
// actions): the low-stock notice names its item (and unit) and site under `item:<id>`, `unit:<id>` and
// `place:<id>`, keys no member id can have. A source that cannot be read is left out and traced; the
// line then says so in words, never a raw id.

/// The sources of names the features add to the feed's map (each reads what it needs from the
/// [Ref]), wired by the app; none until it does.
final eventNameSourcesProvider = Provider<List<Future<Map<String, String>> Function(Ref ref)>>((ref) => const []);

/// Who reads the requests, and the currency of the business they are about.
final requestReaderProvider = Provider.autoDispose<({String? memberId, bool isOwner, String? currency})>((ref) {
  final me = ref.watch(myMemberProvider).value;
  return (
    memberId: me?.id,
    isOwner: me?.isOwner ?? false,
    currency: ref.watch(currentWorkspaceProvider).value?.currencyCode,
  );
});

/// A request to join, as the plan behind it is looked up: the member's row, and whether the person comes back or takes over a
/// record the business kept for them.
typedef JoinAsk = ({String memberId, bool again, bool kept});

/// The plan whoever asks to join would be on, in percent, with its price for a month in minor units (null where a price was
/// agreed with them); null where the business charges none. The app wires it: the events never import the money.
typedef JoinPlan = ({int share, int? monthMinor});

/// The [JoinPlan] of a request, read when its card is shown.
final joinPlanProvider = FutureProvider.autoDispose.family<JoinPlan?, JoinAsk>(
  (ref, ask) async => null,
  name: 'joinPlanProvider',
);

/// Member names, plus what the wired sources add.
final eventNamesProvider = FutureProvider<Map<String, String>>((ref) async {
  final names = {...await ref.watch(memberNamesProvider.future)};
  for (final source in ref.watch(eventNameSourcesProvider)) {
    try {
      names.addAll(await source(ref));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('events', 'names for the feed could not be read: $e', stackTrace: st);
    }
  }
  return names;
}, retry: (_, _) => null, name: 'eventNamesProvider');
