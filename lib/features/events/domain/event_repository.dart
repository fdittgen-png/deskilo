// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'event_decision.dart';
import 'request_waits_from_json.dart';
import 'stuck_decisions_repository.dart';
import 'validation_policy.dart';
import 'workspace_event.dart';

export 'request_waits_from_json.dart';
export 'stuck_decisions_repository.dart';

/// Events boundary. Fetching also triggers the lazy timeout sweep
/// (spec §8.2) until Epic #9 adds a scheduled runner.
abstract class EventRepository implements StuckDecisionsRepository {
  Future<List<WorkspaceEvent>> fetchEvents(String workspaceId, {int limit});

  /// Validator decision on a pending event (#130: possibly one of several
  /// before the quorum confirms); rejecting voids what the event would
  /// have applied (e.g. the tentative reservation).
  Future<void> respond(String eventId, {required bool accept});

  /// Declines [eventId] and says why: [reason], 1 to 500 characters, is read
  /// by whoever may read the request. A decline without words is [respond].
  Future<void> decline(String eventId, String reason);

  /// Takes back the request [eventId] of the signed-in member while nobody
  /// decided it. The same [requestId] answers its first answer, so a lost
  /// answer is asked again without doing anything twice.
  Future<void> withdraw(
    String workspaceId,
    String eventId, {
    required String requestId,
  });

  /// For whom the waiting requests of [workspaceId] wait, as far as the
  /// signed-in member may know.
  Future<DecisionOverview> fetchDecisionOverview(String workspaceId);

  /// Per-validator audit trail for [eventIds], grouped by event id
  /// (#130). Batched so the events screen loads one query per feed.
  Future<Map<String, List<EventDecision>>> fetchDecisions(
    String workspaceId,
    List<String> eventIds,
  );

  /// One event by id, whatever its age (#841). [fetchEvents] returns the
  /// newest hundred, so a document older than that could never show who
  /// released it; this reads the governing event directly.
  Future<WorkspaceEvent?> fetchEvent(String eventId);

  Future<List<ValidationPolicy>> fetchValidationPolicies(String workspaceId);

  /// Request cancelling the outstanding remainder of a partially paid
  /// invoice (0100, #504); returns the pending event id.
  Future<String> requestInvoiceWriteoff(
    String invoiceId, {
    String reason = '',
  });

  /// Request the validated DELETION of a past or checked-in booking
  /// (0097, #492); returns the pending event id.
  Future<String> requestReservationDeletion(
    String reservationId, {
    String reason = '',
  });

  /// #881 — an authorised admin asks to change [memberId]'s payment
  /// conditions (RPC `request_payment_terms_change`, 0154): a pending
  /// 'payment_terms_change' event validators decide; the override is
  /// written on confirm. An empty [terms] asks to inherit again.
  Future<String> requestPaymentTermsChange(
    String memberId, {
    required PaymentTerms terms,
    String reason = '',
  });

  /// How many extra half-days [memberId] asked for in [period] ('YYYY-MM')
  /// and nobody decided yet, however long ago: [fetchEvents] returns the
  /// newest hundred, and an older request waits just the same.
  Future<int> fetchWaitingHalfDays(
    String workspaceId, {
    required String memberId,
    required String period,
  });

  /// Request [halfDays] extra half-days for [period] ('YYYY-MM') beyond
  /// the subscription entitlement (0031). Lands as a pending 'quota'
  /// event that owners/admins validate per policy; returns the event id.
  /// Replayed by [requestId]: the same id with the same content answers the
  /// request it filed, with other content it is refused.
  Future<String> requestQuotaExtension(
    String workspaceId, {
    required String requestId,
    required String period,
    required int halfDays,
  });

  /// Insert-or-update on (workspace_id, event_type) — owner-only per RLS.
  Future<void> upsertValidationPolicy(ValidationPolicy policy);
}
