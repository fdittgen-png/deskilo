// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/contract_schedules.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../demo_money.dart';
import 'demo_contract_periods.dart';

/// #2591 — the demo's expenses, schedules and repartitions, answered from one
/// space's in-memory money store ([DemoMoney]); every other port of
/// that space reads and writes the same store.
class DemoExpenses implements ExpenseRepository {
  DemoExpenses(this._m);

  final DemoMoney _m;

  /// #5203 -- the contracts of the business saved, by the request that saved each.
  final _contractRequests = <String, String>{};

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
    if (amountCents == 0) throw StateError('amount must not be zero');
    if (shares.isEmpty) throw StateError('no shares');
    if (shares.fold(0, (s, x) => s + x.amountCents) != amountCents) {
      throw StateError('shares must add up to the amount');
    }
    final id = 'rep-${_m.nextRepartitionNumber++}';
    final pending = _m.repartitionPolicyConfigured;
    if (!pending) {
      for (final share in shares) {
        _m.ledger.add(
          LedgerEntry(
            id: 'ledger-rep-$id-${share.memberId}',
            memberId: share.memberId,
            kind: amountCents > 0 ? LedgerKind.charge : LedgerKind.credit,
            category: LedgerCategory.adjustment,
            amountCents: share.amountCents.abs(),
            description: title,
            period: period,
            createdAt: _m.clock(),
          ),
        );
      }
    }
    _m.repartitions.insert(
      0,
      ExpenseRepartition(
        id: id,
        title: title,
        amountCents: amountCents,
        method: method,
        period: period,
        shares: shares,
        status: pending ? 'pending' : 'confirmed',
        createdAt: _m.clock(),
        appliedAt: pending ? null : _m.clock(),
      ),
    );
    return id;
  }

  @override
  Future<List<ExpenseRepartition>> fetchExpenseRepartitions(
    String workspaceId,
  ) async => List.of(_m.repartitions);

  @override
  Future<List<ExpenseSchedule>> fetchExpenseSchedules(
    String workspaceId,
  ) async => List.of(_m.expenseSchedules);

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
    _m.createdSchedules.add((
      title: title,
      amountCents: amountCents,
      unit: unit,
      every: every,
      repeatCount: repeatCount,
      endsOn: endsOn,
    ));
    final schedule = ExpenseSchedule(
      id: 'schedule-${_m.expenseSchedules.length + 1}',
      workspaceId: workspaceId,
      // #3293 — the member who set it up, as the session acts.
      memberId: _m.eventRepository?.respondingMemberId ?? 'member-1',
      title: title,
      description: description,
      amountCents: amountCents,
      startsOn: startsOn,
      endsOn: endsOn,
      unit: unit,
      every: every,
      repeatCount: repeatCount,
    );
    _m.expenseSchedules.add(schedule);
    return schedule.id;
  }

  /// #5203 -- a contract the business pays itself: the space's schedule, active from its start, its own contract.
  /// The same request saves it once; a second live contract of the same supplier, amount and rhythm is refused.
  @override
  Future<String> saveBusinessContract(
    String workspaceId,
    BusinessContractDraft draft, {
    required String requestId,
  }) async {
    final known = _contractRequests[requestId];
    if (known != null) return known;
    if (businessContractProblem(draft) != null) {
      throw const PostgrestException(message: 'the contract is refused', code: DkCode.dkx13);
    }
    if (_m.expenseSchedules.any((s) => repeatsLiveContract(s, draft))) {
      throw const PostgrestException(message: 'the supplier has this contract already', code: DkCode.dkx14);
    }
    final id = 'contract-${_m.expenseSchedules.length + 1}';
    _m.expenseSchedules.add(
      ExpenseSchedule(
        id: id,
        workspaceId: workspaceId,
        memberId: _m.eventRepository?.respondingMemberId ?? 'member-1',
        title: draft.title.trim(),
        description: draft.description.trim(),
        amountCents: draft.amountCents!,
        startsOn: draft.startsOn,
        endsOn: draft.endsOn,
        unit: draft.unit,
        every: draft.every,
        repeatCount: draft.repeatCount,
        status: ScheduleStatus.active,
        nextDue: draft.startsOn,
        supplierId: draft.supplierId,
        contractId: id,
      ),
    );
    _contracts.run(id); // the past periods exist when the save returns
    _contractRequests[requestId] = id;
    return id;
  }

  /// The contracts of the space, run by the business's day.
  DemoContractPeriods get _contracts => DemoContractPeriods(
    schedules: _m.expenseSchedules,
    periods: _m.contractPeriods,
    now: _m.clock(),
    actorId: _m.eventRepository?.respondingMemberId ?? 'member-1',
  );

  /// What each request that changed or ended a contract was answered.
  final _contractAnswers = <String, Object>{};

  /// Another price for a contract from a period on; the same request answers the same.
  @override
  Future<BusinessContractChanged> changeBusinessContract(
    String workspaceId, {
    required String scheduleId,
    required int amountCents,
    required DateTime effectiveFrom,
    required String requestId,
  }) async =>
      (_contractAnswers[requestId] ??= _contracts.change(workspaceId, scheduleId, amountCents, effectiveFrom))
          as BusinessContractChanged;

  /// The end of a contract on a day; the same request answers the same.
  @override
  Future<BusinessContractEnded> endBusinessContract(
    String workspaceId, {
    required String scheduleId,
    required DateTime endsOn,
    required String reason,
    required String requestId,
  }) async =>
      (_contractAnswers[requestId] ??= _contracts.end(workspaceId, scheduleId, endsOn, reason))
          as BusinessContractEnded;

  @override
  Future<void> cancelExpenseSchedule(String scheduleId) async {
    final s = _m.expenseSchedules.where((s) => s.id == scheduleId).firstOrNull;
    if (s == null) return;
    // a contract has its own end, as the server refuses it here
    if (s.contractId != null) throw DemoContractPeriods.refused(s.isBusinessContract ? 'contract' : 'lease');
    _contracts.put(s.moved(status: ScheduleStatus.ended, occurrencesDone: s.occurrencesDone, nextDue: null));
  }

  @override
  Future<void> setExpenseScheduleSupplier(
    String scheduleId,
    String? supplierId,
  ) async {
    final i = _m.expenseSchedules.indexWhere((s) => s.id == scheduleId);
    if (i < 0) throw StateError('unknown schedule');
    final s = _m.expenseSchedules[i];
    _m.expenseScheduleSuppliers[scheduleId] = supplierId;
    _m.expenseSchedules[i] = ExpenseSchedule(
      id: s.id,
      workspaceId: s.workspaceId,
      memberId: s.memberId,
      title: s.title,
      description: s.description,
      amountCents: s.amountCents,
      startsOn: s.startsOn,
      endsOn: s.endsOn,
      unit: s.unit,
      every: s.every,
      repeatCount: s.repeatCount,
      status: s.status,
      occurrencesDone: s.occurrencesDone,
      nextDue: s.nextDue,
      supplierId: supplierId,
    );
  }

  @override
  Future<int> sweepExpenseSchedules(String workspaceId) async {
    _m.sweptSchedules++;
    for (final s in [..._m.expenseSchedules.where((s) => s.isBusinessContract)]) {
      _contracts.run(s.id);
    }
    return 0;
  }

  @override
  Future<List<ExpenseOccurrence>> fetchExpenseOccurrences(
    String workspaceId,
  ) async => List.of(_m.expenseOccurrences);

  @override
  Future<void> confirmExpenseOccurrence({
    required String occurrenceId,
    required int amountCents,
    String reason = '',
    String? note,
  }) async {
    final i = _m.expenseOccurrences.indexWhere((o) => o.id == occurrenceId);
    if (i < 0) throw StateError('unknown occurrence');
    final o = _m.expenseOccurrences[i];
    final matches =
        amountCents == (o.scheduledAmountCents ?? o.amountCents) &&
        o.status == OccurrenceStatus.awaitingMember;
    if (!matches && reason.trim().isEmpty) {
      throw StateError('a different amount needs an explanation');
    }
    _m.confirmedOccurrences.add((
      occurrenceId: occurrenceId,
      amountCents: amountCents,
      reason: reason,
    ));
    _m.expenseOccurrences[i] = ExpenseOccurrence(
      id: o.id,
      scheduleId: o.scheduleId,
      workspaceId: o.workspaceId,
      memberId: o.memberId,
      dueOn: o.dueOn,
      amountCents: amountCents,
      note: note ?? o.note,
      deviationReason: reason,
      status: matches
          ? OccurrenceStatus.added
          : OccurrenceStatus.pendingValidation,
      scheduleTitle: o.scheduleTitle,
      scheduledAmountCents: o.scheduledAmountCents,
    );
  }

  @override
  Future<String> submitExpense({
    required String workspaceId,
    required int amountCents,
    required String category,
    String description = '',
    Map<String, Object?>? supply,
    Map<String, Object?>? vat,
  }) async {
    _m.submittedExpenseVat.add(vat);
    _m.submittedExpenses.add((
      amountCents: amountCents,
      category: category,
      description: description,
      supply: supply,
    ));
    return 'evt-expense-${_m.submittedExpenses.length}';
  }

  @override
  Future<void> setExpenseScheduleVat(
    String scheduleId,
    Map<String, Object?>? vat,
  ) async => _m.expenseScheduleVat[scheduleId] = vat;
}
