// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/money/domain/premises_lease.dart';
import '../../time/calendar_days.dart';
import 'lease_commitment_repository.dart';
import 'money/demo_contract_periods.dart' show demoNextDue;

/// #2569 — the lease in memory, with the server's rules that the screen
/// shows: a term supersedes the one in force of its kind the day before it
/// starts, a notice closes every open term, a terminated lease takes nothing
/// more, and the same request answers the same lease.
class FakePremisesLeaseRepository implements PremisesLeaseRepository {
  FakePremisesLeaseRepository([Iterable<PremisesLease> leases = const []])
    : leases = [...leases];

  final List<PremisesLease> leases;

  /// Where the periods of the charges are written; null (a lease alone, in a test) writes none.
  DemoLeasePeriods? periods;

  /// [term] of the lease [leaseId] with its periods settled, or as it is where none are written.
  LeaseTerm _settled(String leaseId, LeaseTerm term) => periods?.settle(leaseId, term) ?? term;

  final Map<String, PremisesLease> _answers = {};
  var _next = 1;

  int _find(String id) {
    final i = leases.indexWhere((l) => l.id == id);
    if (i < 0) throw StateError('unknown lease');
    return i;
  }

  PremisesLease _current(String id, int revision) {
    final l = leases[_find(id)];
    if (l.revision != revision) throw StateError('stale revision');
    return l;
  }

  PremisesLease _put(PremisesLease next, String requestId) {
    leases[_find(next.id)] = next;
    return _answers[requestId] = next;
  }

  PremisesLease _copy(
    PremisesLease l, {
    LeaseStatus? status,
    List<LeaseTerm>? terms,
    ({DateTime given, DateTime end, String reason})? notice,
    List<LeaseSettlement>? settlements,
  }) => PremisesLease(
    id: l.id,
    revision: l.revision + 1,
    supplierId: l.supplierId,
    supplierName: l.supplierName,
    premises: l.premises,
    coveredLevels: l.coveredLevels,
    areaM2: l.areaM2,
    siteId: l.siteId,
    responsibleMemberId: l.responsibleMemberId,
    contractDocumentId: l.contractDocumentId,
    startsOn: l.startsOn,
    fixedUntil: l.fixedUntil,
    noticeMonths: l.noticeMonths,
    noticeDeadline: l.noticeDeadline,
    indexationNote: l.indexationNote,
    depositCents: l.depositCents,
    status: status ?? l.status,
    noticeGivenOn: notice?.given ?? l.noticeGivenOn,
    effectiveEnd: notice?.end ?? l.effectiveEnd,
    terminationReason: notice?.reason ?? l.terminationReason,
    depositDueBackCents: status == LeaseStatus.noticeGiven
        ? l.depositCents
        : l.depositDueBackCents,
    terms: terms ?? l.terms,
    settlements: settlements ?? l.settlements,
  );

  @override
  Future<List<PremisesLease>> fetchLeases(String workspaceId) async => [
    ...leases,
  ];

  @override
  Future<PremisesLease> saveLease(String workspaceId, LeaseDraft draft) async {
    final replay = _answers[draft.requestId];
    if (replay != null) return replay;
    final id = draft.leaseId;
    if (id == null) {
      final deadline = draft.fixedUntil == null
          ? null
          : DateTime(
              draft.fixedUntil!.year,
              draft.fixedUntil!.month - draft.noticeMonths,
              draft.fixedUntil!.day,
            );
      final lease = PremisesLease(
        id: 'demo-lease-${_next++}',
        revision: 1,
        supplierId: draft.supplierId,
        supplierName: draft.supplierId,
        premises: draft.premises,
        coveredLevels: draft.coveredLevels,
        areaM2: draft.areaM2,
        responsibleMemberId: draft.responsibleMemberId,
        contractDocumentId: draft.contractDocumentId,
        startsOn: draft.startsOn,
        fixedUntil: draft.fixedUntil,
        noticeMonths: draft.noticeMonths,
        noticeDeadline: deadline,
        indexationNote: draft.indexationNote,
        depositCents: draft.depositCents,
        status: LeaseStatus.draft,
      );
      leases.insert(0, lease);
      return _answers[draft.requestId] = lease;
    }
    final l = _current(id, draft.revision);
    if (l.terminated) throw StateError('a terminated lease is not edited');
    // an amend changes what the draft carries and keeps the rest, as the server does
    final amended = _copy(l);
    return _put(
      PremisesLease(
        id: amended.id,
        revision: amended.revision,
        supplierId: l.status == LeaseStatus.draft ? draft.supplierId : amended.supplierId,
        supplierName: amended.supplierName,
        premises: draft.premises,
        coveredLevels: draft.coveredLevels,
        areaM2: draft.areaM2,
        siteId: amended.siteId,
        responsibleMemberId: draft.responsibleMemberId ?? amended.responsibleMemberId,
        contractDocumentId: draft.contractDocumentId ?? amended.contractDocumentId,
        startsOn: l.status == LeaseStatus.draft ? draft.startsOn : amended.startsOn,
        fixedUntil: draft.fixedUntil,
        noticeMonths: draft.noticeMonths,
        noticeDeadline: amended.noticeDeadline,
        indexationNote: draft.indexationNote,
        depositCents: draft.depositCents,
        status: amended.status,
        terms: amended.terms,
        settlements: amended.settlements,
      ),
      draft.requestId,
    );
  }

  @override
  Future<PremisesLease> addTerm(
    String workspaceId,
    LeaseTermCommand command,
  ) async {
    final replay = _answers[command.requestId];
    if (replay != null) return replay;
    final l = _current(command.leaseId, command.revision);
    if (l.terminated) throw StateError('a terminated lease takes no term');
    if (command.effectiveFrom.isBefore(l.startsOn)) {
      throw StateError('a term cannot start before the lease');
    }
    final terms = <LeaseTerm>[];
    for (final t in l.terms) {
      final sameCharge = t.kind == command.kind && t.label == command.label;
      if (sameCharge && t.inForce) {
        if (!command.effectiveFrom.isAfter(t.effectiveFrom)) {
          throw StateError('a new term starts after the one in force');
        }
        terms.add(_settled(l.id, leaseTermWith(t, effectiveTo: addCalendarDays(command.effectiveFrom, -1))));
      } else {
        terms.add(t);
      }
    }
    terms.add(
      _settled(
        l.id,
        LeaseTerm(
          id: 'demo-term-${_next++}',
          kind: command.kind,
          label: command.label,
          amountCents: command.amountCents,
          everyMonths: command.everyMonths,
          effectiveFrom: command.effectiveFrom,
        ),
      ),
    );
    return _put(
      _copy(l, status: LeaseStatus.active, terms: terms),
      command.requestId,
    );
  }

  @override
  Future<PremisesLease> giveNotice(
    String workspaceId,
    LeaseNoticeCommand command,
  ) async {
    final replay = _answers[command.requestId];
    if (replay != null) return replay;
    final l = _current(command.leaseId, command.revision);
    if (l.status != LeaseStatus.active) {
      throw StateError('only an active lease is terminated');
    }
    final terms = [
      for (final t in l.terms)
        _settled(l.id, leaseTermWith(t, effectiveTo: t.effectiveTo ?? command.effectiveEnd)),
    ];
    return _put(
      _copy(
        l,
        status: LeaseStatus.noticeGiven,
        terms: terms,
        notice: (
          given: command.givenOn,
          end: command.effectiveEnd,
          reason: command.reason,
        ),
      ),
      command.requestId,
    );
  }

  @override
  Future<PremisesLease> settleCharges(
    String workspaceId,
    LeaseSettlementCommand command,
  ) async {
    final replay = _answers[command.requestId];
    if (replay != null) return replay;
    final l = _current(command.leaseId, command.revision);
    final overlaps = l.settlements.any(
      (s) =>
          !command.periodStart.isAfter(s.periodEnd) &&
          !command.periodEnd.isBefore(s.periodStart),
    );
    if (overlaps) throw StateError('that period is already settled');
    // The advances are what each service-charge term produced in the period.
    var advances = 0;
    for (final t in l.terms.where(
      (t) => t.kind == LeaseTermKind.serviceChargeAdvance,
    )) {
      final from = t.effectiveFrom.isAfter(command.periodStart)
          ? t.effectiveFrom
          : command.periodStart;
      final to = t.effectiveTo != null && t.effectiveTo!.isBefore(command.periodEnd)
          ? t.effectiveTo!
          : command.periodEnd;
      if (to.isBefore(from)) continue;
      final months = (to.year - from.year) * 12 + to.month - from.month + 1;
      advances += months ~/ t.everyMonths * t.amountCents;
    }
    final balance = command.actualCents - advances;
    final terms = [
      ...l.terms,
      if (balance > 0)
        _settled(
          l.id,
          LeaseTerm(
            id: 'demo-term-${_next++}',
            kind: LeaseTermKind.other,
            label: isoDay(command.periodEnd),
            amountCents: balance,
            effectiveFrom: command.dueOn,
            effectiveTo: command.dueOn,
          ),
        ),
    ];
    return _put(
      _copy(
        l,
        terms: terms,
        settlements: [
          ...l.settlements,
          LeaseSettlement(
            id: 'demo-settlement-${_next++}',
            periodStart: command.periodStart,
            periodEnd: command.periodEnd,
            advancesCents: advances,
            actualCents: command.actualCents,
            balanceCents: balance,
            dueOn: command.dueOn,
          ),
        ],
      ),
      command.requestId,
    );
  }
}

/// Writes the periods of the charges of a space's leases where its commitments page lists them, as the server does: a
/// charge has its periods up to the business's day as soon as it is added, and expects nothing after its last day but
/// what a bill is matched to.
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
