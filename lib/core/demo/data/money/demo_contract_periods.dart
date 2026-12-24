// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The contracts the business pays itself, as the server runs them: their periods up to the business's day, a new price
// from a period on, and the end. The schedules are the money store's, the periods the ones the commitments page lists.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/contract_schedules.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../lease_commitment_repository.dart';

/// Runs, changes and ends the contracts among [schedules], their periods kept in [periods].
class DemoContractPeriods {
  DemoContractPeriods({required this.schedules, required this.periods, required DateTime now, required this.actorId})
    : today = DateTime(now.year, now.month, now.day);

  /// Every schedule of the space, contracts and persons' alike.
  final List<ExpenseSchedule> schedules;

  /// Where the periods of the contracts are listed, by contract.
  final FakeLeaseCommitmentRepository periods;

  /// The business's day.
  final DateTime today;

  /// Who acts.
  final String actorId;

  /// The server's refusal of a contract's field.
  static PostgrestException refused(String field) =>
      PostgrestException(message: 'the contract is refused', code: DkCode.dkx13, details: field);

  /// The k-th due day of [s], counted from its anchor.
  static DateTime _due(ExpenseSchedule s, int k) =>
      scheduleDueOn(anchor: s.anchorOn ?? s.startsOn, unit: s.unit, every: s.every, k: k);

  /// The k of the first due day of [s] on or after [from].
  static int _index(ExpenseSchedule s, DateTime from) =>
      scheduleIndexOn(anchor: s.anchorOn ?? s.startsOn, unit: s.unit, every: s.every, from: from);

  /// Puts [s] in the place of the schedule it moves on.
  void put(ExpenseSchedule s) => schedules[schedules.indexWhere((x) => x.id == s.id)] = s;

  /// The contract's schedule [id] in [workspaceId]; refused when it is none of this business, or a lease's.
  ExpenseSchedule _contract(String workspaceId, String id) {
    final s = schedules.where((s) => s.id == id && s.workspaceId == workspaceId && s.contractId != null).firstOrNull;
    if (s == null) throw refused('schedule');
    if (!s.isBusinessContract) throw refused('lease');
    return s;
  }

  /// Writes the due periods of the schedule [id] up to today and settles its state, as `expense_schedule_run`.
  void run(String id) {
    final s = schedules.firstWhere((s) => s.id == id);
    final next = s.nextDue;
    if (s.status != ScheduleStatus.active || next == null) return;
    var k = _index(s, next);
    var done = s.occurrencesDone;
    while (true) {
      final due = _due(s, k);
      final last = s.endsOn;
      final ended = (last != null && due.isAfter(last)) || (s.repeatCount != null && done >= s.repeatCount!);
      if (ended || due.isAfter(today)) {
        put(
          s.moved(
            status: ended ? ScheduleStatus.ended : ScheduleStatus.active,
            occurrencesDone: done,
            nextDue: ended ? null : due,
          ),
        );
        break;
      }
      periods.addPeriod(s.contractId!, scheduleId: s.id, dueOn: due, cents: s.amountCents, label: s.title);
      done++;
      k++;
    }
    _project();
  }

  /// The contracts as the cost figures project them: one entry for each price that has a period to come or written.
  void _project() {
    for (final s in schedules.where((s) => s.isBusinessContract)) {
      periods.businessContracts
        ..removeWhere((c) => c.id == s.id)
        ..add((
          id: s.id,
          amountCents: s.amountCents,
          unit: s.unit.name,
          every: s.every,
          first: s.startsOn,
          endsOn: s.status == ScheduleStatus.active ? s.endsOn : _dayBefore(s),
        ));
    }
  }

  /// The last day an ended price projects nothing after: its end, or the day before its next period.
  static DateTime _dayBefore(ExpenseSchedule s) =>
      s.occurrencesDone == 0 ? DateTime(s.startsOn.year, s.startsOn.month, s.startsOn.day - 1) : s.endsOn ?? s.startsOn;

  /// The schedule [id] when its price may become [cents] from [from] on; refused as the server refuses it.
  ExpenseSchedule _changeable(String workspaceId, String id, int cents, DateTime from) {
    if (cents <= 0) throw refused('amount');
    final s = _contract(workspaceId, id);
    if (s.status != ScheduleStatus.active) throw refused('effective_from');
    if (s.amountCents == cents) throw refused('amount');
    // a matched period keeps its price, and an earlier price is not rewritten behind a later one
    bool blocks(ExpenseSchedule x) =>
        periods.periodsOf(x.id).any((o) => !o.dueOn.isBefore(from) && (x.id != s.id || o.matchedCents != 0));
    if (schedules.where((x) => x.contractId == s.contractId).any(blocks)) throw refused('effective_from');
    if (schedules.any((x) => _twin(x, s, cents))) {
      throw const PostgrestException(message: 'the supplier has this contract already', code: DkCode.dkx14);
    }
    return s;
  }

  /// Whether [x] is another live contract of the supplier of [s] at [cents] in the same rhythm.
  static bool _twin(ExpenseSchedule x, ExpenseSchedule s, int cents) =>
      x.contractId != null &&
      x.contractId != s.contractId &&
      x.supplierId == s.supplierId &&
      x.amountCents == cents &&
      x.unit == s.unit &&
      x.every == s.every &&
      (x.status == ScheduleStatus.active || x.status == ScheduleStatus.pending);

  /// Another price from the first period on or after [from], as `change_business_contract_v1`.
  BusinessContractChanged change(String workspaceId, String id, int cents, DateTime from) {
    final s = _changeable(workspaceId, id, cents, from);
    final written = periods.periodsOf(s.id);
    final before = written.where((o) => o.dueOn.isBefore(from)).length;
    final first = _index(s, s.startsOn);
    final byDay = _index(s, from.isBefore(s.startsOn) ? s.startsOn : from);
    final k = byDay > first + before ? byDay : first + before;
    final day = _due(s, k);
    final last = s.endsOn;
    if ((last != null && day.isAfter(last)) || (s.repeatCount != null && k - first >= s.repeatCount!)) {
      throw refused('effective_from');
    }
    final next = ExpenseSchedule(
      id: '${s.contractId}-price-${schedules.where((x) => x.contractId == s.contractId).length + 1}',
      workspaceId: s.workspaceId,
      memberId: s.memberId,
      title: s.title,
      description: s.description,
      amountCents: cents,
      startsOn: day,
      endsOn: s.endsOn,
      unit: s.unit,
      every: s.every,
      repeatCount: s.repeatCount == null ? null : s.repeatCount! - (k - first),
      status: ScheduleStatus.active,
      nextDue: day,
      supplierId: s.supplierId,
      textFacts: s.textFacts,
      contractId: s.contractId,
      anchorOn: s.anchorOn ?? s.startsOn,
    );
    periods.removePeriods({for (final o in written.skip(before)) o.id});
    if (!day.isAfter(s.startsOn)) {
      put(s.moved(status: ScheduleStatus.ended, occurrencesDone: 0, nextDue: null, endsOn: s.startsOn));
    } else {
      put(
        s.moved(
          status: ScheduleStatus.active,
          occurrencesDone: before,
          nextDue: _due(s, first + before),
          endsOn: DateTime(day.year, day.month, day.day - 1),
        ),
      );
      run(s.id);
    }
    schedules.add(next);
    run(next.id);
    return BusinessContractChanged(
      id: next.id,
      contractId: s.contractId!,
      previousId: s.id,
      effectiveFrom: day,
    );
  }

  /// Ends every price of the contract on [on], as `end_business_contract_v1`: the open periods after it go.
  BusinessContractEnded end(String workspaceId, String id, DateTime on, String reason) {
    if (reason.trim().length > contractEndReasonMax) throw refused('reason');
    final asked = _contract(workspaceId, id);
    var removed = 0;
    for (final s in schedules.where((x) => x.contractId == asked.contractId).toList()) {
      final gone = {
        for (final o in periods.periodsOf(s.id))
          if (o.dueOn.isAfter(on) && o.matchedCents == 0) o.id,
      };
      removed += gone.length;
      periods.removePeriods(gone);
      final live = s.status == ScheduleStatus.active;
      final early = s.startsOn.isAfter(on);
      final last = s.endsOn != null && s.endsOn!.isBefore(on) ? s.endsOn! : on;
      put(
        s.moved(
          status: early ? ScheduleStatus.ended : s.status,
          occurrencesDone: periods.periodsOf(s.id).length,
          nextDue: early ? null : s.nextDue,
          endsOn: early ? s.startsOn : last,
          endReason: live || s.id == id ? reason.trim() : null,
          endedByMemberId: live || s.id == id ? actorId : null,
        ),
      );
      run(s.id);
    }
    _project();
    final ended = schedules.firstWhere((s) => s.id == id).endsOn!;
    return BusinessContractEnded(
      id: id,
      contractId: asked.contractId!,
      endsOn: ended.isBefore(on) ? ended : on,
      removed: removed,
    );
  }
}

/// The k-th due day of a rhythm that began on [first], its [unit] by the server's name.
DateTime demoDueOn(DateTime first, String unit, int every, int k) =>
    scheduleDueOn(anchor: first, unit: ScheduleUnit.fromDb(unit), every: every, k: k);

/// The first due day after [last] of a rhythm that began on [first]: counted from [first], as the sweep counts.
DateTime demoNextDue(DateTime first, String unit, int every, DateTime last) {
  final from = DateTime(last.year, last.month, last.day + 1);
  final k = scheduleIndexOn(anchor: first, unit: ScheduleUnit.fromDb(unit), every: every, from: from);
  return demoDueOn(first, unit, every, k);
}
