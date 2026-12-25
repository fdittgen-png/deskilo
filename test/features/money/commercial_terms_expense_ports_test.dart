// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2591 C4 — the commercial terms and the legacy expense adapter are ports
// of their own: the expense commands are built with a fake of that port
// alone, and the composed repository hands every call to the port it was
// given.
import 'package:deskilo/features/money/application/submit_expense.dart';
import 'package:deskilo/features/money/domain/expense_repository.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

class _Expenses implements ExpenseRepository {
  final calls = <String>[];

  @override
  Future<String> submitExpense({
    required String workspaceId,
    required int amountCents,
    required String category,
    String description = '',
    Map<String, Object?>? supply,
    Map<String, Object?>? vat,
  }) async {
    calls.add('submit:$workspaceId:$amountCents');
    return 'ev-1';
  }

  @override
  Future<List<ExpenseSchedule>> fetchExpenseSchedules(
    String workspaceId,
  ) async {
    calls.add('schedules:$workspaceId');
    return const [];
  }

  @override
  Future<String> distributeExpense({
    required String workspaceId,
    required String title,
    required int amountCents,
    required RepartitionMethod method,
    required String period,
    required List<RepartitionShare> shares,
    String? sourceEventId,
  }) => throw UnimplementedError();

  @override
  Future<List<ExpenseRepartition>> fetchExpenseRepartitions(
    String workspaceId,
  ) => throw UnimplementedError();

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
  }) => throw UnimplementedError();

  @override
  Future<String> saveBusinessContract(
    String workspaceId,
    BusinessContractDraft draft, {
    required String requestId,
  }) => throw UnimplementedError();

  @override
  Future<BusinessContractChanged> changeBusinessContract(
    String workspaceId, {
    required String scheduleId,
    required int amountCents,
    required DateTime effectiveFrom,
    required String requestId,
  }) => throw UnimplementedError();

  @override
  Future<BusinessContractEnded> endBusinessContract(
    String workspaceId, {
    required String scheduleId,
    required DateTime endsOn,
    required String reason,
    required String requestId,
  }) => throw UnimplementedError();

  @override
  Future<void> cancelExpenseSchedule(String scheduleId) =>
      throw UnimplementedError();

  @override
  Future<void> setExpenseScheduleVat(
    String scheduleId,
    Map<String, Object?>? vat,
  ) => throw UnimplementedError();

  @override
  Future<void> setExpenseScheduleSupplier(
    String scheduleId,
    String? supplierId,
  ) => throw UnimplementedError();

  @override
  Future<int> sweepExpenseSchedules(String workspaceId) =>
      throw UnimplementedError();

  @override
  Future<List<ExpenseOccurrence>> fetchExpenseOccurrences(String workspaceId) =>
      throw UnimplementedError();

  @override
  Future<void> confirmExpenseOccurrence({
    required String occurrenceId,
    required int amountCents,
    String reason = '',
    String? note,
  }) => throw UnimplementedError();
}

void main() {
  test('submitting an expense needs the expense port alone', () async {
    final expenses = _Expenses();
    final outcome = await Expenses(
      expenses,
    ).submit('w1', const ExpenseDraft(locale: 'en_US', amount: '12.00', category: 'supplies'));

    expect(outcome, ExpenseOutcome.submitted);

    expect(expenses.calls, ['submit:w1:1200']);
  });
}
