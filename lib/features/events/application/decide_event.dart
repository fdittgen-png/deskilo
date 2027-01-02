// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1306 — deciding a pending event, from wherever the question is asked.
//
// The events face asked it alone until the bell could be switched off;
// the calendar asks it too now. Both surfaces say "Accept" or "Decline" —
// ADR 0024 puts what that MEANS here: record the decision, then refresh
// every surface that renders bookings, money or the decision trail,
// because a quorum may keep the event pending and only the fresh decision
// row moves it off this member's pile.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/realtime/invalidation_map.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/event_repository.dart';
import '../domain/left_out_invoice.dart';
import '../domain/workspace_event.dart';
import '../providers/decided_here_provider.dart';
import '../providers/event_providers.dart';

/// Sends the answer to [eventId]. Only a decline that says why needs the newer call; every other answer is the one each
/// server knows.
Future<void> _answer(WidgetRef ref, String eventId, {required bool accept, required String reason}) {
  final events = ref.read(eventRepositoryProvider), words = reason.trim();
  return accept || words.isEmpty ? events.respond(eventId, accept: accept) : events.decline(eventId, words);
}

/// Whether [error] is that of a server from before the words of a decline: nothing was decided.
bool declineWordsUnknown(Object error) => serverErrorCode(error) == PgCode.pgrstFunctionNotFound;

/// Records this member's decision on [eventId].
///
/// Returns null when it landed, and the request has then left this member's pile. A request that was decided already is
/// as done as one decided now: null too, and [onDecidedBefore] is told. On a refusal it returns the server's own
/// reason — an empty string when the failure carried none — because a
/// hidden reason cost a debug round-trip once already (#107). [onRefused]
/// gets the refusal itself, for a caller that has a sentence for it. Whatever the
/// answer, the lists are read again: the caller's page may be gone by then. A decline carries its [reason], if any.
Future<String?> decideEvent(WidgetRef ref, String eventId,
    {required bool accept, String reason = '', void Function(Object error)? onRefused, void Function()? onDecidedBefore}) async {
  // taken now: the row that asked leaves with the answer
  final lists = SavedTables(ref, decisionMutationTables);
  final container = ProviderScope.containerOf(ref.context, listen: false);
  try {
    await _answer(ref, eventId, accept: accept, reason: reason);
  } on Object catch (e, st) {
    if (refusalCodeOf(e).code != DkCode.dkd01) {
      TraceLogger.instance
          .error('events', 'respond failed', error: e, stackTrace: st);
      unawaited(lists.refresh());
      onRefused?.call(e);
      return serverErrorMessage(e) ?? '';
    }
    TraceLogger.instance.log(TraceLevel.info, 'events', 'the request was decided already');
    onDecidedBefore?.call();
  }
  await _leavesPile(container, eventId);
  unawaited(lists.refresh());
  return null;
}

/// Takes [eventId], whose decision the server has, off this member's pile and its count, over the lists as they were
/// read. The lists are read again only after it: a pile that waits for them would show the request until they are there.
Future<void> _leavesPile(ProviderContainer container, String eventId) async {
  container.read(decidedHereProvider.notifier).add(
    eventId,
    events: container.read(eventsProvider).value,
    decisions: container.read(eventDecisionsProvider).value,
  );
  if (container.read(eventsProvider).isCurrent && container.read(eventDecisionsProvider).isCurrent) {
    // both lists are there, so this reads nothing from the server
    await container.read(myPendingEventCountProvider.future).then((_) {}, onError: (_) {});
  }
}

/// Takes back the waiting request [eventId] of [workspaceId], which the reader asked for. [requestId] stays the same for
/// a retry of the same tap, so a lost answer never makes a second step. A refusal is thrown as the server gave it: the
/// caller's guarded action says it, and refreshes the pages itself once it succeeded.
Future<void> withdrawEvent(WidgetRef ref, {required String workspaceId, required String eventId, required String requestId}) =>
    ref.read(eventRepositoryProvider).withdraw(workspaceId, eventId, requestId: requestId);

/// Records this member's decision on [eventId], which then leaves their pile: true when it landed now, false when the
/// request was decided already, which is as done. Any other refusal is thrown as the server gave it: the caller's guarded
/// action says it, and refreshes the pages itself. A decline carries its [reason], if any.
Future<bool> answerEvent(WidgetRef ref, String eventId, {required bool accept, String reason = ''}) async {
  final container = ProviderScope.containerOf(ref.context, listen: false);
  var now = true;
  try {
    await _answer(ref, eventId, accept: accept, reason: reason);
  } on Object catch (e, st) {
    if (refusalCodeOf(e).code != DkCode.dkd01) Error.throwWithStackTrace(e, st);
    now = false;
  }
  await _leavesPile(container, eventId);
  return now;
}

/// The invoices the payment [asked], approved a moment ago, named and did not reach, read from [events]: the answer of the
/// decision does not carry them. Empty without a read for any other request, and while other people still have to approve.
/// Null when it could not be read: that is not known then, and never "nothing".
Future<List<LeftOutInvoice>?> invoicesLeftOut(EventRepository events, WorkspaceEvent asked) async =>
    namesInvoices(asked) ? leftOutOfPayment(events, asked.id) : const [];

/// The same of a payment known to name an invoice, by the [id] of its event.
Future<List<LeftOutInvoice>?> leftOutOfPayment(EventRepository events, String id) async {
  try {
    final now = await events.fetchEvent(id);
    return now == null ? null : leftOutInvoicesOf(now);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('events', 'what an approved payment left open was not read', error: e, stackTrace: st);
    return null;
  }
}

/// #3587 — records this member's decision on [eventId] and reads the event
/// back, because a quorum may keep it pending after this member's yes:
/// [approved] once its effect happened, [pending] while it waits for other
/// deciders (both false when it ended otherwise or can no longer be read).
/// A refusal is not swallowed: the server's own error is thrown, so the
/// caller's guarded action says it in words.
Future<({bool approved, bool pending})> decideEventAndRead(
  WidgetRef ref,
  String eventId, {
  required bool accept,
}) async {
  final events = ref.read(eventRepositoryProvider);
  await events.respond(eventId, accept: accept);
  invalidateDecisionData(ref);
  final event = await events.fetchEvent(eventId);
  return (
    approved: event?.status == EventStatus.confirmed ||
        event?.status == EventStatus.applied,
    pending: event?.isPending ?? false,
  );
}
