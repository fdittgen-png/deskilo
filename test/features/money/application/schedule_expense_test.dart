// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1449 — the amount decides what answering a scheduled expense MEANS,
// and the command refuses the write the rule does not allow. The card
// used to state the rule three times and check it nowhere.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/schedule_expense.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/expense_schedule_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The Demo's recurring expenses, whose VAT is answered with [vat].
class _VatAnswered extends DemoExpenses {
  _VatAnswered(super._m, this.vat);

  final Object vat;

  @override
  Future<void> setExpenseScheduleVat(String scheduleId, Map<String, Object?>? vat) =>
      Future.error(this.vat, StackTrace.current);
}

ExpenseOccurrence _occurrence({
  OccurrenceStatus status = OccurrenceStatus.awaitingMember,
}) =>
    ExpenseOccurrence(
      id: 'o-1',
      scheduleId: 's-1',
      workspaceId: 'ws-1',
      memberId: 'm-1',
      dueOn: DateTime.utc(2026, 9),
      amountCents: 5000,
      scheduledAmountCents: 5000,
      status: status,
    );

ExpenseSchedule _schedule(ScheduleStatus status) => ExpenseSchedule(
      id: 's-1',
      workspaceId: 'ws-1',
      memberId: 'm-1',
      title: 'Internet',
      amountCents: 5000,
      startsOn: DateTime.utc(2026, 9),
      unit: ScheduleUnit.month,
      status: status,
    );

DemoMoney _repo({
  ExpenseOccurrence? occurrence,
  ExpenseSchedule? schedule,
}) {
  final repo = DemoMoney();
  if (occurrence != null) repo.expenseOccurrences.add(occurrence);
  if (schedule != null) repo.expenseSchedules.add(schedule);
  return repo;
}

void main() {
  group('answering an occurrence', () {
    test('at the validated amount it is settled on the spot', () async {
      final repo = _repo(occurrence: _occurrence());
      expect(
        await ExpenseSchedules(repo.expenses)
            .answer(occurrence: _occurrence(), amountCents: 5000, reason: ''),
        OccurrenceAnswer.settled,
      );
      expect(repo.expenseOccurrences.single.status, OccurrenceStatus.added);
    });

    test('at a different amount WITHOUT an explanation nothing is written',
        () async {
      final repo = _repo(occurrence: _occurrence());
      expect(
        await ExpenseSchedules(repo.expenses).answer(
            occurrence: _occurrence(), amountCents: 6200, reason: '   '),
        OccurrenceAnswer.explanationMissing,
      );
      expect(repo.confirmedOccurrences, isEmpty,
          reason: 'the validators would receive a changed figure with '
              'nothing to judge it by');
    });

    test('at a different amount WITH one it goes for validation', () async {
      final repo = _repo(occurrence: _occurrence());
      expect(
        await ExpenseSchedules(repo.expenses).answer(
            occurrence: _occurrence(),
            amountCents: 6200,
            reason: ' the invoice rose '),
        OccurrenceAnswer.forValidation,
      );
      expect(repo.confirmedOccurrences.single.reason, 'the invoice rose');
      expect(repo.expenseOccurrences.single.status,
          OccurrenceStatus.pendingValidation);
    });

    test('a rejected one is a resend, so even the validated amount needs '
        'an explanation', () async {
      final rejected = _occurrence(status: OccurrenceStatus.rejected);
      final repo = _repo(occurrence: rejected);
      expect(
        await ExpenseSchedules(repo.expenses)
            .answer(occurrence: rejected, amountCents: 5000, reason: ''),
        OccurrenceAnswer.explanationMissing,
      );
      expect(repo.confirmedOccurrences, isEmpty);
    });

    test('no amount asks nothing, so nothing is written', () async {
      final repo = _repo(occurrence: _occurrence());
      expect(
        await ExpenseSchedules(repo.expenses)
            .answer(occurrence: _occurrence(), amountCents: null, reason: ''),
        OccurrenceAnswer.noAmount,
      );
      expect(repo.confirmedOccurrences, isEmpty);
    });
  });

  group('ending a schedule', () {
    test('an active one can be stopped', () async {
      final repo = _repo(schedule: _schedule(ScheduleStatus.active));
      expect(
        await ExpenseSchedules(repo.expenses).end(_schedule(ScheduleStatus.active)),
        isTrue,
      );
      expect(repo.expenseSchedules.single.status, ScheduleStatus.ended);
    });

    test('an ended one has nothing left to stop', () async {
      final repo = _repo(schedule: _schedule(ScheduleStatus.ended));
      expect(
        await ExpenseSchedules(repo.expenses).end(_schedule(ScheduleStatus.ended)),
        isFalse,
      );
      expect(repo.createdSchedules, isEmpty);
    });
  });

  group('scheduling', () {
    test('a nameless or zero schedule is refused, and writes nothing',
        () async {
      final repo = DemoMoney();
      for (final (title, cents) in [('  ', 900), ('Internet', 0), ('Internet', null)]) {
        expect(await _schedules(repo, title: title, cents: cents), isA<ScheduleIncomplete>());
      }
      expect(repo.createdSchedules, isEmpty);
    });

    test('a named one with an amount is scheduled', () async {
      final repo = DemoMoney();
      expect(await _schedules(repo, title: ' Internet ', cents: 900), _recorded(ScheduleStatus.pending));
      expect(repo.createdSchedules.single.title, 'Internet');
    });

    test('asked again it says how the schedule stands now, and writes nothing on one that is over', () async {
      final repo = DemoMoney();
      Future<ScheduleSent> again() => _schedules(
        repo,
        title: 'Internet',
        cents: 900,
        again: true,
        details: const ScheduleDetails(supplierId: 'acme'),
      );
      await _schedules(repo, title: 'Internet', cents: 900);
      expect(await again(), _recorded(ScheduleStatus.pending));
      expect(repo.expenseSchedules.single.supplierId, 'acme');
      for (final over in [ScheduleStatus.rejected, ScheduleStatus.ended]) {
        repo.expenseSchedules[0] = ExpenseSchedule(
          id: repo.expenseSchedules.single.id,
          workspaceId: 'ws-1',
          memberId: repo.expenseSchedules.single.memberId,
          title: 'Internet',
          amountCents: 900,
          startsOn: DateTime.utc(2026, 9),
          unit: ScheduleUnit.month,
          status: over,
        );
        expect(await again(), _recorded(over));
        expect(repo.expenseSchedules.single.supplierId, isNull);
      }
      expect(repo.createdSchedules, hasLength(1));
    });

    test('a VAT that is refused leaves the schedule recorded, without its supplier; one that is not answered is thrown', () async {
      final repo = DemoMoney();
      Future<ScheduleSent> withVat(Object answer) => ExpenseSchedules(_VatAnswered(repo, answer)).schedule(
        'ws-1',
        ExpenseScheduleDraft(
          title: 'Internet',
          amountCents: 900,
          startsOn: DateTime.utc(2026, 9),
          unit: ScheduleUnit.month,
        ),
        requestId: 'internet',
        details: const ScheduleDetails(vat: {'percent': 20}, supplierId: 'acme'),
      );
      expect(
        await withVat(const PostgrestException(message: 'no such rate', code: PgCode.raiseException)),
        isA<ScheduleDetailRefused>().having((s) => s.detail, 'detail', ScheduleDetail.vat),
      );
      expect(repo.expenseSchedules.single.supplierId, isNull);
      await expectLater(withVat(TimeoutException('the answer is lost')), throwsA(isA<TransportFailure>()));
    });

    test('asked again and not to be read, it is recorded and how it stands is left open', () async {
      final repo = DemoMoney();
      await _schedules(repo, title: 'Internet', cents: 900);
      repo.expenseSchedules.clear();
      expect(await _schedules(repo, title: 'Internet', cents: 900, again: true), _recorded(null));
    });
  });
}

Matcher _recorded(ScheduleStatus? status) => isA<ScheduleRecorded>().having((s) => s.status, 'status', status);

Future<ScheduleSent> _schedules(
  DemoMoney repo, {
  required String title,
  required int? cents,
  bool again = false,
  ScheduleDetails details = const ScheduleDetails(),
}) =>
    ExpenseSchedules(repo.expenses).schedule(
      'ws-1',
      ExpenseScheduleDraft(
        title: title,
        amountCents: cents,
        startsOn: DateTime.utc(2026, 9),
        unit: ScheduleUnit.month,
      ),
      requestId: 'internet',
      again: again,
      details: details,
    );
