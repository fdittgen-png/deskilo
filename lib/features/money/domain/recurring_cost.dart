// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A cost the business pays again and again, as a person sees it: one entry, however many prices it had. The server keeps
// one schedule per price; here the schedules of a contract are read together.
import 'expense_schedule.dart';
import 'lease_commitment.dart';
import 'schedule_cadence.dart';

/// Where a recurring cost of the business stands.
enum RecurringCostState {
  /// It goes on until somebody ends it.
  running,

  /// It still runs, and its last day is known.
  ending,

  /// Nothing is expected any more.
  ended,
}

/// One contract of the business with every price it had.
class RecurringCost {
  /// Reads the [schedules] of one contract; there is at least one.
  RecurringCost(Iterable<ExpenseSchedule> schedules) : prices = _inOrder(schedules);

  /// The prices, the first one first. A price every period of which moved to the next one never counted and is left out.
  final List<ExpenseSchedule> prices;

  /// The latest price: it carries the end of the contract, and a change or an end is asked on it.
  ExpenseSchedule get latest => prices.last;

  /// The contract all prices belong to: the address of the entry.
  String get id => latest.contractId ?? latest.id;

  /// What the contract is for.
  String get title => latest.title;

  /// The supplier it is paid to.
  String? get supplierId => latest.supplierId;

  /// The first day of the contract.
  DateTime get since => prices.first.startsOn;

  /// The price the next expected period has, or the last one when nothing is expected any more.
  ExpenseSchedule get next => prices.where(_expects).firstOrNull ?? latest;

  /// The day of the next expected period; null once ended.
  DateTime? get nextDue => state == RecurringCostState.ended ? null : next.nextDue;

  /// The last day of the contract: the day it was given, or the last of a counted number of periods. Null: none.
  DateTime? get until => latest.endsOn ?? _lastCounted(latest);

  /// Whether it runs, ends or has ended.
  RecurringCostState get state => !prices.any(_live)
      ? RecurringCostState.ended
      : until == null
      ? RecurringCostState.running
      : RecurringCostState.ending;

  /// The first period on or after [from] that a new price would count for; null when none is left.
  DateTime? firstPeriodFrom(DateTime from) {
    final anchor = latest.anchorOn ?? latest.startsOn;
    final start = from.isBefore(latest.startsOn) ? latest.startsOn : from;
    final k = scheduleIndexOn(anchor: anchor, unit: latest.unit, every: latest.every, from: start);
    final due = scheduleDueOn(anchor: anchor, unit: latest.unit, every: latest.every, k: k);
    final last = until;
    return last != null && due.isAfter(last) ? null : due;
  }

  /// Whether [s] may still write a period.
  static bool _live(ExpenseSchedule s) => s.status == ScheduleStatus.pending || s.status == ScheduleStatus.active;

  /// Whether [s] is live and its next day is inside its own time: a price followed by another one is not.
  static bool _expects(ExpenseSchedule s) {
    final due = s.nextDue;
    final end = s.endsOn;
    return _live(s) && due != null && (end == null || !due.isAfter(end));
  }

  /// The day of the last period of [s] when it repeats a counted number of times.
  static DateTime? _lastCounted(ExpenseSchedule s) {
    final count = s.repeatCount;
    if (count == null || count < 1) return null;
    final anchor = s.anchorOn ?? s.startsOn;
    final first = scheduleIndexOn(anchor: anchor, unit: s.unit, every: s.every, from: s.startsOn);
    return scheduleDueOn(anchor: anchor, unit: s.unit, every: s.every, k: first + count - 1);
  }

  /// [schedules] by their first day; of two that start the same day the ended one was replaced and is dropped.
  static List<ExpenseSchedule> _inOrder(Iterable<ExpenseSchedule> schedules) {
    final all = [...schedules];
    bool replaced(ExpenseSchedule s) =>
        !_live(s) && all.any((o) => o.id != s.id && o.startsOn == s.startsOn && o.anchorOn != null && (_live(o) || s.anchorOn == null));
    final kept = [for (final s in all) if (!replaced(s)) s];
    return (kept.isEmpty ? all : kept)..sort((a, b) => a.startsOn.compareTo(b.startsOn));
  }
}

/// The recurring costs among [schedules]: the running ones by their next day, then the ended ones, the last ended first.
/// Persons' own expenses, leases and rented rooms are not among them.
List<RecurringCost> recurringCosts(Iterable<ExpenseSchedule> schedules) {
  final byContract = <String, List<ExpenseSchedule>>{};
  for (final s in schedules) {
    if (s.isBusinessContract) (byContract[s.contractId!] ??= []).add(s);
  }
  return [for (final prices in byContract.values) RecurringCost(prices)]..sort(_byNextDay);
}

/// Running before ended; the earlier next day first; the later end first among the ended.
int _byNextDay(RecurringCost a, RecurringCost b) {
  final x = a.nextDue;
  final y = b.nextDue;
  if (x != null && y != null) return x.compareTo(y);
  if (x != null) return -1;
  if (y != null) return 1;
  return (b.until ?? b.since).compareTo(a.until ?? a.since);
}

/// The period among [all] that still expects money and lies nearest [day], the earlier one of two as near; null when every
/// period has its bill.
CommitmentOccurrence? openPeriodNear(Iterable<CommitmentOccurrence> all, DateTime day) {
  int gap(CommitmentOccurrence o) => daysApart(o.dueOn, day);
  CommitmentOccurrence? near;
  for (final o in all) {
    if (o.remainingCents <= 0) continue;
    final best = near;
    if (best == null || gap(o) < gap(best) || (gap(o) == gap(best) && o.dueOn.isBefore(best.dueOn))) near = o;
  }
  return near;
}

/// How many days lie between [a] and [b], whichever comes first; their hours do not count.
int daysApart(DateTime a, DateTime b) =>
    DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();

/// Whether [schedules] hold the rent of a lease or of a rented room, which has its own page.
bool hasRentElsewhere(Iterable<ExpenseSchedule> schedules) =>
    schedules.any((s) => s.contractId != null && !s.isBusinessContract);
