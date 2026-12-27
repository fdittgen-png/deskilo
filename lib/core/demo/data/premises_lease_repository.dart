// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/money/domain/lease_use.dart';
import '../../../features/money/domain/premises_lease.dart';
import '../../../features/reservations/domain/reservation.dart';
import '../../codes/dk_code.dart';
import '../../places/plan_places.dart';
import '../../time/calendar_days.dart';
import 'lease_commitment_repository.dart';
import 'money/demo_contract_periods.dart' show demoNextDue;
import 'purchases/demo_purchase_rules.dart' show demoRefused;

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

  /// The plan the places of a lease are on; null (a lease alone, in a test) takes every place as it is sent.
  PlanPlaces Function()? plan;

  /// The bookings of the space, for what stands on the places of a lease; null (a lease alone, in a test) has none.
  Iterable<Reservation> Function()? bookings;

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

  /// [l] after a change, one revision on; with [readPlaces] only its places are called anew for a reader and nothing changed.
  /// Its first amount is kept only while it is a draft: the first term says it from then on.
  PremisesLease _copy(
    PremisesLease l, {
    LeaseStatus? status,
    List<LeaseTerm>? terms,
    ({DateTime given, DateTime end, String reason})? notice,
    List<LeaseSettlement>? settlements,
    List<LeasePlace>? readPlaces,
    LeaseAfter? after,
  }) => PremisesLease(
    id: l.id,
    revision: readPlaces == null ? l.revision + 1 : l.revision,
    supplierId: l.supplierId,
    supplierName: l.supplierName,
    premises: l.premises,
    coveredLevels: l.coveredLevels,
    places: readPlaces ?? l.places,
    firstAmountCents: (status ?? l.status) == LeaseStatus.draft ? l.firstAmountCents : null,
    firstEveryMonths: (status ?? l.status) == LeaseStatus.draft ? l.firstEveryMonths : null,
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
    after: after,
  );

  /// The bookings on, in or around [places] between two moments, earliest first. Classes are kept by no store the leases know.
  List<LeaseStanding> _standing(Iterable<PlaceRef> places, DateTime from, DateTime? to) {
    final on = plan?.call();
    if (on == null) return const [];
    bool meets(PlaceRef a, PlaceRef b) => a == b || (on[a] != null && on.above(on[a]!).any((up) => up.ref == b));
    final found = <LeaseStanding>[];
    for (final b in bookings?.call() ?? const <Reservation>[]) {
      if (!b.isActive || !b.endsAt.isAfter(from) || (to != null && !b.startsAt.isBefore(to))) continue;
      final at = [
        (PlaceKind.seat, b.seatId),
        (PlaceKind.desk, b.deskId),
        (PlaceKind.office, b.officeId),
        (PlaceKind.level, b.levelId),
      ].where((t) => t.$2 != null).firstOrNull;
      final target = at == null ? null : on[(kind: at.$1.name, id: at.$2!)];
      if (target == null || !places.any((p) => meets(target.ref, p) || meets(p, target.ref))) continue;
      found.add(LeaseStanding(place: target.name, startsAt: b.startsAt, endsAt: b.endsAt));
    }
    return found..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  /// The day after [day], from which on a place is no longer covered.
  static DateTime _dayAfter(DateTime day) => DateTime.utc(day.year, day.month, day.day + 1);

  /// What stands on the places of [l] after their last day, where they have one.
  LeaseAfter _afterOf(PremisesLease l) {
    final seen = <LeaseStanding>{};
    for (final p in l.places) {
      final ends = [?p.to, ?l.effectiveEnd]..sort();
      if (ends.isEmpty) continue;
      final stays = l.places.any((other) => other.ref == p.ref && other.to == null && l.effectiveEnd == null);
      if (!stays) seen.addAll(_standing([p.ref], _dayAfter(ends.first), null));
    }
    return LeaseAfter(bookings: seen.toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt)));
  }

  /// [l] as the answer to a change that may end a place's time.
  PremisesLease _answered(PremisesLease l, String requestId) => _answers[requestId] = _copy(l, readPlaces: l.places, after: _afterOf(l));

  @override
  Future<LeaseUse> placesUse(String workspaceId, String leaseId, {required DateTime on}) async {
    final l = leases[_find(leaseId)], known = plan?.call();
    final monday = DateTime.utc(on.year, on.month, on.day - on.weekday + 1), sunday = monday.add(const Duration(days: 6));
    bool covered(LeasePlace p) =>
        !(p.from ?? l.startsOn).isAfter(sunday) && ![?p.to, ?l.effectiveEnd].any((last) => _dayAfter(last).isBefore(_dayAfter(monday)));
    return LeaseUse(
      from: monday,
      to: sunday,
      places: [
        for (final p in l.places)
          if (covered(p))
            LeasePlaceUse(
              kind: p.kind,
              id: p.id,
              path: _named(p, p.from ?? l.startsOn).path,
              from: p.from,
              to: p.to,
              // a seat is what is booked in the Demo
              bookable: known?.all.any((s) => s.kind == PlaceKind.seat && (s.ref == p.ref || known.above(s).any((up) => up.ref == p.ref))) ?? false,
              bookings: _standing([p.ref], monday, _dayAfter(sunday)),
            ),
      ],
      after: l.status == LeaseStatus.draft ? const LeaseAfter() : _afterOf(l),
    );
  }

  @override
  Future<List<PremisesLease>> fetchLeases(String workspaceId) async => [
    for (final l in leases)
      // a place is called what the plan calls it now
      if (plan == null || l.places.isEmpty)
        l
      else
        _copy(l, readPlaces: [for (final p in l.places) _named(p, p.from ?? l.startsOn)]),
  ];

  @override
  Future<PremisesLease> saveLease(String workspaceId, LeaseDraft draft) async {
    final replay = _answers[draft.requestId];
    if (replay != null) return replay;
    final id = draft.leaseId;
    if (id == null) {
      final places = _placesOf(draft, null);
      _checkCovered(places);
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
        places: places,
        firstAmountCents: draft.first?.cents,
        firstEveryMonths: draft.first?.everyMonths,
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
    if (draft.first != null && l.status != LeaseStatus.draft) {
      throw demoRefused(DkCode.dkg11, 'a lease that runs has its amounts as terms', {
        'field': 'first_amount_cents',
        'reason': 'not_draft',
      });
    }
    final places = _placesOf(draft, l);
    _checkCovered(places, id: l.id);
    // an amend changes what the draft carries and keeps the rest, as the server does
    final amended = _copy(l);
    final saved = _put(
      PremisesLease(
        id: amended.id,
        revision: amended.revision,
        supplierId: l.status == LeaseStatus.draft ? draft.supplierId : amended.supplierId,
        supplierName: amended.supplierName,
        premises: draft.premises,
        coveredLevels: draft.coveredLevels,
        places: places,
        firstAmountCents: draft.first == null ? amended.firstAmountCents : draft.first!.cents,
        firstEveryMonths: draft.first == null ? amended.firstEveryMonths : draft.first!.everyMonths,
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
    final gaveBack = l.status != LeaseStatus.draft && l.places.any((p) => p.to == null && !places.any((q) => q.ref == p.ref && q.to == null));
    return gaveBack ? _answered(saved, draft.requestId) : saved;
  }

  /// The places of [draft] as the lease [had] will hold them, each with its first day and its name on the plan. One from before
  /// the lease, one until a day before it begins and one the plan does not have are refused; a place [had] already may be gone.
  List<LeasePlace> _placesOf(LeaseDraft draft, PremisesLease? had) {
    final starts = had == null || had.status == LeaseStatus.draft ? draft.startsOn : had.startsOn;
    final sent = draft.places;
    if (sent == null) {
      return [
        for (final p in had?.places ?? const <LeasePlace>[]) if (p.from == had?.startsOn) _named(p, starts) else p,
      ];
    }
    final on = plan?.call();
    for (final (n, p) in sent.indexed) {
      final from = p.from ?? starts;
      final name = on?[p.ref]?.name ?? p.name;
      Never refuse(String field, String reason, Map<String, Object?> more) => throw demoRefused(
        DkCode.dkg11,
        'the place $name of a lease is refused: $reason',
        {'field': 'places[$n].$field', 'reason': reason, ...more},
      );
      if (on != null && on[p.ref] == null && !(had?.places.any((h) => h.ref == p.ref) ?? false)) {
        refuse('id', 'unknown', {'kind': p.kind, 'id': p.id});
      }
      if (from.isBefore(starts)) refuse('from', 'before_start', {'name': name, 'starts_on': isoDay(starts)});
      if (p.to?.isBefore(from) ?? false) refuse('to', 'before_from', {'name': name, 'from': isoDay(from)});
    }
    return [for (final p in sent) _named(p, p.from ?? starts)];
  }

  /// [place] from the day [from] on, with its name and path as the plan has them now.
  LeasePlace _named(LeasePlace place, DateTime from) {
    final on = plan?.call();
    final at = on?[place.ref];
    return LeasePlace(
      kind: place.kind,
      id: place.id,
      name: on == null ? place.name : at?.name ?? '',
      path: [
        if (on == null) ...place.path,
        if (on != null && at != null) ...[for (final up in on.above(at).toList().reversed) up.name, at.name],
      ],
      from: from,
      to: place.to,
    );
  }

  /// Refuses [places] of the lease [id] that cover a place twice at one time, or one a running lease covers: the place itself,
  /// what it is part of or what is part of it.
  void _checkCovered(List<LeasePlace> places, {String? id}) {
    _checkOwn(places);
    for (final l in leases) {
      if (l.id != id && l.status != LeaseStatus.draft && l.status != LeaseStatus.ended) _checkAgainst(l, places);
    }
  }

  /// Whether [a] is [b] or part of it.
  bool _within(LeasePlace a, LeasePlace b) {
    if (a.ref == b.ref) return true;
    final on = plan?.call();
    final at = on?[a.ref];
    return on != null && at != null && on.above(at).any((up) => up.ref == b.ref);
  }

  /// How a refusal names [place].
  Map<String, Object?> _said(LeasePlace place) => {
    'kind': place.kind,
    'id': place.id,
    'name': plan?.call()[place.ref]?.name ?? place.name,
    'path': place.path,
  };

  /// Refuses [places] of one lease when one is named twice for the same days or is part of another.
  void _checkOwn(List<LeasePlace> places) {
    for (final (n, a) in places.indexed) {
      final b = places.indexed
          .where((o) => o.$1 != n && _within(a, o.$2) && _bothCovered(a, o.$2.from, o.$2.to) != null)
          .firstOrNull
          ?.$2;
      if (b == null) continue;
      throw demoRefused(DkCode.dkg11, 'a place of a lease is named twice', {
        'field': 'places',
        'reason': a.ref == b.ref ? 'twice' : 'part_of',
        'place': _said(a),
        'other': _said(b),
      });
    }
  }

  /// Refuses [places] when the running lease [l] covers one of them on the same days; it covers nothing after the day it ends.
  void _checkAgainst(PremisesLease l, List<LeasePlace> places) {
    final end = l.effectiveEnd;
    for (final b in l.places) {
      final last = b.to == null || (end != null && end.isBefore(b.to!)) ? end : b.to;
      for (final a in places.where((a) => _within(a, b) || _within(b, a))) {
        final both = _bothCovered(a, b.from, last);
        if (both == null) continue;
        throw demoRefused(DkCode.dkg11, 'a running lease covers this place already', {
          'field': 'places',
          'reason': 'covered',
          'place': _said(a),
          'other': _said(b),
          'lease': {'id': l.id, 'premises': l.premises, 'supplier_name': l.supplierName},
          'from': isoDay(both.from),
          'to': both.to == null ? null : isoDay(both.to!),
        });
      }
    }
  }

  /// The days on which [a] and a place covered from [from] until [to] are both covered, or null when there are none.
  static ({DateTime from, DateTime? to})? _bothCovered(LeasePlace a, DateTime? from, DateTime? to) {
    if (a.from == null || from == null || (to != null && to.isBefore(from))) return null;
    final first = a.from!.isAfter(from) ? a.from! : from;
    final last = a.to == null || (to != null && to.isBefore(a.to!)) ? to : a.to;
    return last != null && last.isBefore(first) ? null : (from: first, to: last);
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
    if (l.status == LeaseStatus.draft) _checkCovered(l.places, id: l.id);
    final terms = <LeaseTerm>[];
    for (final t in l.terms) {
      final sameCharge = t.kind == command.kind && t.label == command.label;
      if (sameCharge && t.inForce) {
        if (!command.effectiveFrom.isAfter(t.effectiveFrom)) {
          throw StateError('a new term starts after the one in force');
        }
        terms.add(_settled(l.id, _termWith(t, effectiveTo: addCalendarDays(command.effectiveFrom, -1))));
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
        _settled(l.id, _termWith(t, effectiveTo: t.effectiveTo ?? command.effectiveEnd)),
    ];
    final ended = _put(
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
    return _answered(ended, command.requestId);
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
    return _termWith(
      term,
      occurrencesDone: term.occurrencesDone + _periods.periodsOf(term.id).length - before.length,
    );
  }
}

/// [term] with another last day or another number of periods, the rest as it is.
LeaseTerm _termWith(LeaseTerm term, {DateTime? effectiveTo, int? occurrencesDone}) => LeaseTerm(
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
