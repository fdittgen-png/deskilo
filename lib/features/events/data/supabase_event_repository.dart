// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_names.dart';
import '../../../core/data/sweep_throttle.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/event_decision.dart';
import '../domain/event_repository.dart';
import '../domain/validation_policy.dart';
import '../domain/workspace_event.dart';
import 'supabase_stuck_decisions.dart';

class SupabaseEventRepository with SupabaseStuckDecisions implements EventRepository {
  SupabaseEventRepository(this._client, {required this._sweeps});

  final SupabaseClient _client;

  @override
  SupabaseClient get client => _client;

  /// #1909 — one timeout sweep in flight per workspace: concurrent feed
  /// reads (several screens refreshing at once) share it instead of each
  /// running the multi-pass sweep. #3099 — and at most one per interval.
  final SweepThrottle _sweeps;

  Future<void> _sweep(String workspaceId) => _sweeps.run(
        workspaceId,
        () => _client.rpc<dynamic>('sweep_pending_events',
            params: {'p_workspace_id': workspaceId}),
      );

  /// #1909 — newest first in the order the index already holds
  /// (`created_at DESC` is NULLS FIRST; the column is NOT NULL, so this is
  /// the same order the feed always meant), with `id` as the tie-breaker
  /// that makes paging total. The default `nullsFirst: false` emitted
  /// `nullslast`, which the index cannot serve: the feed scanned every
  /// event of the workspace and sorted them (measured: 713 rows and a
  /// top-N sort for 100, against 101 rows and an incremental sort).
  PostgrestTransformBuilder<PostgrestList> _newestFirst(
          PostgrestFilterBuilder<PostgrestList> q) =>
      q
          .order('created_at', ascending: false, nullsFirst: true)
          .order('id', ascending: false, nullsFirst: true);

  @override
  Future<List<WorkspaceEvent>> fetchEvents(
    String workspaceId, {
    int limit = 100,
  }) async {
    // Lazy timeout sweep before reading (spec §8.2). #3103 — never fatal,
    // like the day-end sweep: a sweep that fails (function missing, denied,
    // transient) must not fail the feed and re-sweep on every retry; the
    // next read tries again.
    try {
      await _sweep(workspaceId);
    } on Object catch (e, st) {
      TraceLogger.instance
          .warn('events', 'timeout sweep failed', error: e, stackTrace: st);
    }
    // #1310 S2 — a limit of 0 means "everything", for the export.
    //
    // The feed asks for a page and gets one; the workspace export asks
    // for the whole history and used to pass limit: 10000, which is a
    // silent truncation dressed up as a big number. Paging is the only
    // form that cannot stop short.
    if (limit <= 0) {
      final rows = await fetchAllPages(
        table: ServerTable.events,
        build: () => _newestFirst(
            _client.from(ServerTable.events).select().eq('workspace_id', workspaceId)),
      );
      return rows.map(_fromRow).toList();
    }
    final rows = await _newestFirst(
            _client.from(ServerTable.events).select().eq('workspace_id', workspaceId))
        .limit(limit);
    return rows.map(_fromRow).toList();
  }

  @override
  Future<void> respond(String eventId, {required bool accept}) async {
    await _client.rpc<dynamic>('respond_to_event', params: {
      'p_event_id': eventId,
      'p_accept': accept,
    });
  }

  @override
  Future<void> decline(String eventId, String reason) =>
      _client.rpc<Object?>('decline_event_v1', params: {'p_event_id': eventId, 'p_reason': reason});

  @override
  Future<void> withdraw(
    String workspaceId,
    String eventId, {
    required String requestId,
  }) async {
    await _client.rpc<Object?>('withdraw_event_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_event_id': eventId,
    });
  }

  @override
  Future<DecisionOverview> fetchDecisionOverview(String workspaceId) async => DecisionOverview.fromJson(
        await _client.rpc<Object?>('decision_waits_v1', params: {'p_workspace_id': workspaceId}),
      );

  @override
  Future<String> requestInvoiceWriteoff(
    String invoiceId, {
    String reason = '',
  }) async {
    final result =
        await _client.rpc<dynamic>('request_invoice_writeoff', params: {
      'p_invoice_id': invoiceId,
      'p_reason': reason,
    });
    return result as String;
  }

  @override
  Future<String> requestReservationDeletion(
    String reservationId, {
    String reason = '',
  }) async {
    final result = await _client
        .rpc<dynamic>('request_reservation_deletion', params: {
      'p_reservation_id': reservationId,
      'p_reason': reason,
    });
    return result as String;
  }

  @override
  Future<String> requestPaymentTermsChange(
    String memberId, {
    required PaymentTerms terms,
    String reason = '',
  }) async {
    final result =
        await _client.rpc<dynamic>('request_payment_terms_change', params: {
      'p_member_id': memberId,
      'p_terms': terms.toJson(),
      'p_reason': reason,
    });
    return result as String;
  }

  @override
  Future<int> fetchWaitingHalfDays(
    String workspaceId, {
    required String memberId,
    required String period,
  }) async {
    final rows = await fetchAllPages(
      table: ServerTable.events,
      build: () => _newestFirst(
        _client
            .from(ServerTable.events)
            .select()
            .eq('workspace_id', workspaceId)
            .eq('type', EventType.quota.dbName)
            .eq('status', EventStatus.pending.name)
            .eq('actor_member_id', memberId)
            .eq('payload->>period', period),
      ),
    );
    var halfDays = 0;
    for (final event in rows.map(_fromRow)) {
      if (event.payload['half_days'] case final int asked) halfDays += asked;
    }
    return halfDays;
  }

  @override
  Future<String> requestQuotaExtension(
    String workspaceId, {
    required String requestId,
    required String period,
    required int halfDays,
  }) async {
    final result =
        await _client.rpc<dynamic>('request_quota_extension', params: {
      'p_workspace_id': workspaceId,
      'p_period': period,
      'p_half_days': halfDays,
      'p_request_id': requestId,
    });
    return result as String;
  }

  @override
  Future<Map<String, List<EventDecision>>> fetchDecisions(
    String workspaceId,
    List<String> eventIds,
  ) async {
    if (eventIds.isEmpty) return const {};
    // RLS already scopes rows to events of workspaces I belong to.
    // #1909 — the ids in bounded chunks, each read to the end, totally
    // ordered (one unbounded `in.(…)` URL grew with the feed).
    final rows = await fetchAllIn(
      table: 'event_decisions',
      ids: eventIds,
      build: (chunk) => _client
          .from('event_decisions')
          .select()
          .inFilter('event_id', chunk)
          .order('decided_at', ascending: true)
          .order('id', ascending: true),
    );
    final grouped = <String, List<EventDecision>>{};
    for (final row in rows) {
      final decision = _decisionFromRow(row);
      grouped.putIfAbsent(decision.eventId, () => []).add(decision);
    }
    return grouped;
  }

  @override
  Future<WorkspaceEvent?> fetchEvent(String eventId) async {
    final rows = await _client
        .from(ServerTable.events)
        .select()
        .eq('id', eventId)
        .limit(1);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<List<ValidationPolicy>> fetchValidationPolicies(
    String workspaceId,
  ) async {
    final rows = await fetchConfigurationList(table: 'validation_policies', build: () => _client
        .from('validation_policies')
        .select()
        .eq('workspace_id', workspaceId)
        .order('id', ascending: true));
    return rows.map(_policyFromRow).toList();
  }

  @override
  Future<void> upsertValidationPolicy(ValidationPolicy policy) async {
    await _client.from('validation_policies').upsert(
      {
        if (policy.id != null) 'id': policy.id,
        'workspace_id': policy.workspaceId,
        'event_type': policy.eventType,
        'required_count': policy.requiredCount,
        'admins_may_validate': policy.adminsMayValidate,
        'eligible_admin_ids': policy.eligibleAdminIds,
        'owner_required': policy.ownerRequired,
        // #629 — reservation_delete only; false everywhere else.
        'auto_validate_admin': policy.autoValidateAdmin,
        'auto_validate_owner': policy.autoValidateOwner,
        'validator_scope': policy.validatorScope,
        // #840 — the owner's own-act exception, and one-at-a-time asking.
        'owner_may_self_validate': policy.ownerMaySelfValidate,
        'sequential': policy.sequential,
        // #982 — the amount threshold.
        'min_amount_cents': policy.minAmountCents,
      },
      onConflict: 'workspace_id,event_type',
    );
  }

  WorkspaceEvent _fromRow(Map<String, dynamic> row) => WorkspaceEvent(
        system: SystemColumns.fromRow(row),
        id: row['id'] as String,
        workspaceId: row['workspace_id'] as String,
        type: EventType.fromDb(row['type'] as String),
        action: EventAction.fromDb(row['action'] as String),
        actorMemberId: row['actor_member_id'] as String,
        subjectMemberId: row['subject_member_id'] as String,
        reservationId: row['reservation_id'] as String?,
        payload: (row['payload'] as Map).cast<String, dynamic>(),
        status: EventStatus.fromDb(row['status'] as String),
        createdAt: DateTime.parse(row['created_at'] as String),
        decidedAt: row['decided_at'] == null
            ? null
            : DateTime.parse(row['decided_at'] as String),
      );

  EventDecision _decisionFromRow(Map<String, dynamic> row) => EventDecision(
        system: SystemColumns.fromRow(row),
        id: row['id'] as String,
        eventId: row['event_id'] as String,
        memberId: row['member_id'] as String?,
        accept: row['decision'] as String == 'accept',
        decidedBySystem: row['decided_by_system'] as bool,
        decidedAt: DateTime.parse(row['decided_at'] as String),
        // a server from before the words has no such column
        reason: row['reason'] as String?,
      );

  ValidationPolicy _policyFromRow(Map<String, dynamic> row) =>
      ValidationPolicy(
        system: SystemColumns.fromRow(row),
        id: row['id'] as String,
        workspaceId: row['workspace_id'] as String,
        eventType: row['event_type'] as String?,
        requiredCount: row['required_count'] as int,
        adminsMayValidate: row['admins_may_validate'] as bool,
        eligibleAdminIds:
            (row['eligible_admin_ids'] as List).cast<String>(),
        ownerRequired: row['owner_required'] as bool,
        autoValidateAdmin: row['auto_validate_admin'] as bool? ?? false,
        autoValidateOwner: row['auto_validate_owner'] as bool? ?? false,
        validatorScope: row['validator_scope'] as String? ?? 'admins',
        ownerMaySelfValidate:
            row['owner_may_self_validate'] as bool? ?? false,
        sequential: row['sequential'] as bool? ?? false,
        minAmountCents: row['min_amount_cents'] as int? ?? 0,
      );
}
