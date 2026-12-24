// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a lease expects in the Demo, written as the server writes it: a charge has its periods up to the business's day
// as soon as it is added, and expects nothing after its last day but what a bill is matched to.
import '../../../features/money/domain/premises_lease.dart';
import 'lease_commitment_repository.dart';
import 'money/demo_contract_periods.dart' show demoNextDue;

/// Writes the periods of the charges of a space's leases where its commitments page lists them.
class DemoLeasePeriods {
  DemoLeasePeriods(this._periods, {required this.clock});

  final FakeLeaseCommitmentRepository _periods;

  /// The time in the space; its day is the last one a period is written for.
  final DateTime Function() clock;

  /// Settles the periods of [term] of the lease [leaseId]: the open ones after its last day go, those due up to today
  /// are written. Answers the term with the number of periods it has now.
  LeaseTerm settle(String leaseId, LeaseTerm term) {
    final before = _periods.periodsOf(term.id);
    final last = term.effectiveTo;
    if (last != null) {
      _periods.removePeriods({
        for (final o in before)
          if (o.dueOn.isAfter(last) && o.matchedCents == 0) o.id,
      });
    }
    DateTime next(DateTime after) => demoNextDue(term.effectiveFrom, 'month', term.everyMonths, after);
    final now = clock();
    final kept = _periods.periodsOf(term.id);
    var due = kept.isEmpty ? term.effectiveFrom : next(kept.last.dueOn);
    while (!due.isAfter(now) && (last == null || !due.isAfter(last))) {
      _periods.addPeriod(
        leaseId,
        scheduleId: term.id,
        dueOn: due,
        cents: term.amountCents,
        label: term.label,
        termId: term.id,
      );
      due = next(due);
    }
    return leaseTermWith(
      term,
      occurrencesDone: term.occurrencesDone + _periods.periodsOf(term.id).length - before.length,
    );
  }
}

/// [term] with another last day or another number of periods, the rest as it is.
LeaseTerm leaseTermWith(LeaseTerm term, {DateTime? effectiveTo, int? occurrencesDone}) => LeaseTerm(
  id: term.id,
  kind: term.kind,
  label: term.label,
  amountCents: term.amountCents,
  everyMonths: term.everyMonths,
  effectiveFrom: term.effectiveFrom,
  effectiveTo: effectiveTo ?? term.effectiveTo,
  occurrencesDone: occurrencesDone ?? term.occurrencesDone,
  textFacts: term.textFacts,
);
