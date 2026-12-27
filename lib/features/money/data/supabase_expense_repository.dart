// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/retry.dart';
import '../domain/expense_repository.dart';
import '../domain/expense_schedule.dart';

/// #2591 C4 — the legacy expense adapter, with its own client. The bodies
/// are the ones that lived in the money repository's part files.
class SupabaseExpenseRepository implements ExpenseRepository {
  SupabaseExpenseRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<String> distributeExpense({
    required String workspaceId,
    required String title,
    required int amountCents,
    required RepartitionMethod method,
    required String period,
    required List<RepartitionShare> shares,
    String? sourceEventId,
  }) async {
    return _once('distribute_expense', {
      'p_workspace_id': workspaceId,
      'p_title': title,
      'p_amount_cents': amountCents,
      'p_method': method.name,
      'p_period': period,
      'p_shares': [for (final s in shares) s.toJson()],
      'p_source_event_id': sourceEventId,
    });
  }

  @override
  Future<List<ExpenseRepartition>> fetchExpenseRepartitions(
    String workspaceId,
  ) async {
    final rows = await fetchConfigurationList(table: 'expense_repartitions', build: () => _client
        .from('expense_repartitions')
        .select()
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: false)
        .order('id', ascending: true));
    return [
      for (final row in rows)
        ExpenseRepartition.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  @override
  Future<List<ExpenseSchedule>> fetchExpenseSchedules(
    String workspaceId,
  ) async {
    final rows = await fetchConfigurationList(table: 'expense_schedules', build: () => _client
        .from('expense_schedules')
        .select()
        .eq('workspace_id', workspaceId)
        .order('created_at', ascending: false)
        .order('id', ascending: true));
    return [
      for (final r in rows as List)
        ExpenseSchedule.fromDb(
          r as Map<String, dynamic>,
          contractId: r['contract_id'] as String?,
          anchorOn: DateTime.tryParse(r['anchor_on'] as String? ?? ''),
          endReason: r['end_reason'] as String? ?? '',
          endedByMemberId: r['ended_by_member_id'] as String?,
        ),
    ];
  }

  @override
  Future<String> createExpenseSchedule({
    required String workspaceId,
    required String title,
    required int amountCents,
    required DateTime startsOn,
    required ScheduleUnit unit,
    int every = 1,
    int? repeatCount,
    DateTime? endsOn,
    String description = '',
  }) async {
    final id = await _client.rpc<dynamic>(
      'create_expense_schedule',
      params: {
        'p_workspace_id': workspaceId,
        'p_title': title,
        'p_amount_cents': amountCents,
        'p_starts_on': startsOn.toIso8601String().substring(0, 10),
        'p_unit': unit.name,
        'p_every': every,
        'p_repeat_count': repeatCount,
        'p_ends_on': endsOn?.toIso8601String().substring(0, 10),
        'p_description': description,
      },
    );
    return id as String;
  }

  @override
  Future<String> saveBusinessContract(
    String workspaceId,
    BusinessContractDraft draft, {
    required String requestId,
  }) async {
    final answer = await _client.rpc<Object?>(
      'save_business_contract_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_contract': draft.toJson(),
        'p_request_id': requestId,
      },
    );
    return JsonReader.of(answer, context: 'business contract').string('id');
  }

  /// Sends the new price and reads which schedule carries it.
  @override
  Future<BusinessContractChanged> changeBusinessContract(
    String workspaceId, {
    required String scheduleId,
    required int amountCents,
    required DateTime effectiveFrom,
    required String requestId,
  }) async => BusinessContractChanged.fromJson(
    await _client.rpc<Object?>(
      'change_business_contract_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_schedule_id': scheduleId,
        'p_amount_cents': amountCents,
        'p_effective_from': isoDay(effectiveFrom),
        'p_request_id': requestId,
      },
    ),
  );

  /// Sends the last day and the reason, and reads how the contract ends.
  @override
  Future<BusinessContractEnded> endBusinessContract(
    String workspaceId, {
    required String scheduleId,
    required DateTime endsOn,
    required String reason,
    required String requestId,
  }) async => BusinessContractEnded.fromJson(
    await _client.rpc<Object?>(
      'end_business_contract_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_schedule_id': scheduleId,
        'p_ends_on': isoDay(endsOn),
        'p_reason': reason,
        'p_request_id': requestId,
      },
    ),
  );

  @override
  Future<void> cancelExpenseSchedule(String scheduleId) => _client.rpc(
    'cancel_expense_schedule',
    params: {'p_schedule_id': scheduleId},
  );

  @override
  Future<void> setExpenseScheduleVat(
    String scheduleId,
    Map<String, Object?>? vat,
  ) => _client.rpc<void>(
    'set_expense_schedule_vat',
    params: {'p_schedule_id': scheduleId, 'p_vat': vat},
  );

  @override
  Future<void> setExpenseScheduleSupplier(
    String scheduleId,
    String? supplierId,
  ) => _client.rpc<void>(
    'set_expense_schedule_supplier',
    params: {'p_schedule_id': scheduleId, 'p_supplier_id': supplierId},
  );

  @override
  Future<int> sweepExpenseSchedules(String workspaceId) async {
    final n = await _client.rpc<void>(
      'sweep_expense_schedules',
      params: {'p_workspace_id': workspaceId},
    );
    return (n as num?)?.toInt() ?? 0;
  }

  @override
  Future<List<ExpenseOccurrence>> fetchExpenseOccurrences(
    String workspaceId,
  ) async {
    final rows = await fetchAllPages(table: 'expense_occurrences', build: () => _client.from('expense_occurrences')
        // #2569 — a contract occurrence (a lease) is an expected obligation,
        // matched to the supplier invoice, so only outlays are confirmed here.
        // Two foreign keys lead to the schedule, and the server refuses a read
        // that leaves it the choice. The one named here carries the business
        // too. The rows still come under the table's own name.
        .select(
          '*, expense_schedules!expense_occurrences_schedule_id_same_workspace!inner(title, amount_cents, origin)',
        )
        .eq('workspace_id', workspaceId)
        .eq('expense_schedules.origin', 'member_outlay')
        .order('due_on', ascending: true)
        .order('id', ascending: true));
    return [
      for (final r in rows as List)
        ExpenseOccurrence.fromDb(r as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> confirmExpenseOccurrence({
    required String occurrenceId,
    required int amountCents,
    String reason = '',
    String? note,
  }) => _client.rpc(
    'confirm_expense_occurrence',
    params: {
      'p_occurrence_id': occurrenceId,
      'p_amount_cents': amountCents,
      'p_reason': reason,
      'p_note': note,
    },
  );

  @override
  Future<String> submitExpense({
    required String workspaceId,
    required int amountCents,
    required String category,
    String description = '',
    Map<String, Object?>? supply,
    Map<String, Object?>? vat,
  }) async {
    return _once('submit_expense', {
      'p_workspace_id': workspaceId,
      'p_amount_cents': amountCents,
      'p_category': category,
      'p_description': description,
      // #731 — a supply: {name | service_id, quantity, unit_price_cents}.
      'p_supply': supply,
      // #2357 — sent only with VAT, so an older server still answers.
      'p_vat': ?vat,
    });
  }

  /// #4674 — [command] once per request: one request id, drawn here once, so a retry after a lost answer gets the
  /// first answer (1087's `<command>_once`), never a second act.
  Future<String> _once(String command, Map<String, Object?> params) async {
    final requestId = newRequestId();
    final answer = await retryTransient(
      command,
      () => _client.rpc<dynamic>('${command}_once', params: {...params, 'p_request_id': requestId}),
    );
    return (answer as Map)['id'] as String;
  }
}
