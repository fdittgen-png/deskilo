// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/money/domain/premises_lease.dart';
import '../../codes/dk_code.dart';
import '../../places/plan_places.dart';
import '../../time/calendar_days.dart';
import '../demo_place_use.dart';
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

  /// What stands on the places of the business; null (a lease alone, in a test) has nothing standing.
  DemoPlaceUse? use;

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

  /// [l] after a change, one revision on; with [read] only its places are called anew for a reader, with what ends with them
  /// where an answer says so, and nothing changed.
  /// Its first amount is kept only while it is a draft: the first term says it from then on.
  PremisesLease _copy(
    PremisesLease l, {
    LeaseStatus? status,
    List<LeaseTerm>? terms,
    ({DateTime given, DateTime end, String reason})? notice,
    List<LeaseSettlement>? settlements,
    ({List<LeasePlace> places, LeaseAfter? after})? read,
  }) => PremisesLease(
    id: l.id,
    revision: read == null ? l.revision + 1 : l.revision,
    supplierId: l.supplierId,
    supplierName: l.supplierName,
    premises: l.premises,
    coveredLevels: l.coveredLevels,
    places: read?.places ?? l.places,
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
    after: read?.after,
  );

  /// How many of each kind a list shows; its total counts all.
  static const _shown = 50;

  /// The place [ref] with all it is part of [on] the plan.
  static Set<PlaceRef> _around(PlaceRef ref, PlanPlaces? on) {
    final at = on?[ref];
    return {ref, if (on != null && at != null) for (final up in on.above(at)) up.ref};
  }

  /// The inner one of [a] and [b] with all it is part of, when one lies in the other or is the other [on] the plan;
  /// else null.
  static Set<PlaceRef>? _meeting(PlaceRef a, PlaceRef b, PlanPlaces? on) {
    final aroundA = _around(a, on);
    if (aroundA.contains(b)) return aroundA;
    final aroundB = _around(b, on);
    return aroundB.contains(a) ? aroundB : null;
  }

  /// [at] as a calendar day, whichever clock it was made on.
  static DateTime _day(DateTime at) => DateTime.utc(at.year, at.month, at.day);

  /// The later of two moments, and the earlier one.
  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

  /// The first and the last day of [p] in a lease that begins on [starts] and ends on [end]; the last is null while it is open.
  static ({DateTime from, DateTime? last}) _days(LeasePlace p, DateTime starts, DateTime? end) {
    final ends = [?p.to, ?end];
    return (from: _day(p.from ?? starts), last: ends.isEmpty ? null : ends.map(_day).reduce(_earlier));
  }

  /// Whether [day] is one of [days].
  static bool _holds(({DateTime from, DateTime? last}) days, DateTime day) =>
      !day.isBefore(days.from) && !(days.last?.isBefore(day) ?? false);

  /// The days on which a lease of the business covers one of [inner]; a draft covers nothing.
  List<({DateTime from, DateTime? last})> _coveredDays(Set<PlaceRef> inner) => [
    for (final l in leases)
      if (l.status != LeaseStatus.draft)
        for (final p in l.places)
          if (inner.contains(p.ref)) _days(p, l.startsOn, l.effectiveEnd),
  ];

  /// The last day of each place of [l] that has one. A place whose time had not come when the lease ends is missing from the day
  /// it was to come.
  Map<PlaceRef, DateTime> _lastDays(PremisesLease l) {
    final ended = <PlaceRef, DateTime>{};
    for (final p in l.places) {
      final (:from, :last) = _days(p, l.startsOn, l.effectiveEnd);
      if (last == null) continue;
      final gone = _later(last, addCalendarDays(from, -1));
      ended.update(p.ref, (had) => _earlier(had, gone), ifAbsent: () => gone);
    }
    return ended;
  }

  /// What the change from [before] to [after], a running lease, took away from today on: each place with its last day.
  Map<PlaceRef, DateTime> _givenBack(PremisesLease before, List<LeasePlace> after) {
    final today = use == null ? _day(before.startsOn) : use!.dayOf(use!.now);
    final gone = <PlaceRef, DateTime>{};
    for (final ref in {for (final p in before.places) p.ref}) {
      final had = [for (final p in before.places) if (p.ref == ref) _days(p, before.startsOn, null)];
      final has = [for (final p in after) if (p.ref == ref) _days(p, before.startsOn, null)];
      // the first day that is missing is today, the first of an old period or the one after a new one
      final first = [
        today,
        for (final days in had) days.from,
        for (final days in has)
          if (days.last case final last?) addCalendarDays(last, 1),
      ].where((d) => !d.isBefore(today) && had.any((h) => _holds(h, d)) && !has.any((h) => _holds(h, d)));
      if (first.isNotEmpty) gone[ref] = addCalendarDays(first.reduce(_earlier), -1);
    }
    return gone;
  }

  /// What stands on the places [ended] after the last day of each. Not listed: what is over by now, and what stands on a place
  /// that a lease of the business still covers on all of its days after the last one.
  Future<LeaseAfter> _afterOf(Map<PlaceRef, DateTime> ended) async {
    final use = this.use, on = plan?.call();
    if (use == null || ended.isEmpty) return const LeaseAfter();
    final first = use.startOf(addCalendarDays(ended.values.reduce(_earlier), 1));
    final classes = <LeaseStanding>[], bookings = <LeaseStanding>[];
    for (final s in await use.between(_later(use.now, first), null)) {
      // an end at midnight is the day before
      final until = use.dayOf(s.endsAt.subtract(const Duration(microseconds: 1)));
      final lost = ended.entries.any((e) {
        final inner = _meeting(s.at.ref, e.key, on), next = addCalendarDays(e.value, 1);
        if (inner == null || until.isBefore(next)) return false;
        final covered = _coveredDays(inner);
        for (var day = _later(use.dayOf(s.startsAt), next); !day.isAfter(until); day = addCalendarDays(day, 1)) {
          if (!covered.any((c) => _holds(c, day))) return true;
        }
        return false;
      });
      if (lost) (s.isClass ? classes : bookings).add(_told(s));
    }
    final weekly = await _weeklyAfter(use, ended);
    return LeaseAfter(
      classes: classes.take(_shown).toList(),
      bookings: bookings.take(_shown).toList(),
      weekly: weekly.take(_shown).toList(),
      classesTotal: classes.length,
      bookingsTotal: bookings.length,
      weeklyTotal: weekly.length,
    );
  }

  /// The weekly classes that go on after the places [ended], each once with the first day it has no place.
  Future<List<LeaseWeekly>> _weeklyAfter(DemoPlaceUse use, Map<PlaceRef, DateTime> ended) async {
    final today = use.dayOf(use.now), on = plan?.call();
    final lost = <({DemoWeeklyClass entry, DateTime day})>[];
    for (final w in await use.weekly()) {
      DateTime? day;
      for (final MapEntry(key: ref, value: last) in ended.entries) {
        final inner = _meeting(w.at.ref, ref, on);
        if (inner == null) continue;
        final covered = _coveredDays(inner), from = _later(addCalendarDays(last, 1), today);
        // one without an end is followed for a year past the last change of what the leases cover: after it nothing changes
        final change = [from, for (final c in covered) c.last ?? c.from].reduce(_later);
        final missing = w
            .dates(from, w.until ?? addCalendarDays(change, 378))
            .where((d) => !covered.any((c) => _holds(c, _day(d))))
            .firstOrNull;
        if (missing != null) day = day == null ? missing : _earlier(day, missing);
      }
      if (day != null) lost.add((entry: w, day: day));
    }
    lost.sort((a, b) {
      final byDay = a.entry.weekday.compareTo(b.entry.weekday);
      return byDay != 0 ? byDay : a.entry.startMinute.compareTo(b.entry.startMinute);
    });
    return [
      for (final (:entry, :day) in lost)
        LeaseWeekly(
          title: entry.title,
          room: entry.room,
          place: entry.at.name,
          from: day,
          start: DateTime(day.year, day.month, day.day, 0, entry.startMinute),
        ),
    ];
  }

  /// [s] as a reader of the lease is told of it.
  static LeaseStanding _told(DemoStanding s) =>
      LeaseStanding(title: s.title, room: s.room, place: s.at.name, startsAt: s.startsAt, endsAt: s.endsAt);

  /// [l] as the answer to a change that ended the time of the places [ended].
  Future<PremisesLease> _answered(PremisesLease l, Map<PlaceRef, DateTime> ended, String requestId) async =>
      _answers[requestId] = _copy(l, read: (places: l.places, after: await _afterOf(ended)));

  @override
  Future<LeaseUse> placesUse(String workspaceId, String leaseId, {required DateTime on}) async {
    final l = leases[_find(leaseId)], use = this.use;
    final monday = DateTime.utc(on.year, on.month, on.day - on.weekday + 1), sunday = addCalendarDays(monday, 6);
    final standing = use == null
        ? const <DemoStanding>[]
        : await use.between(use.startOf(monday), use.startOf(addCalendarDays(sunday, 1)));
    final rooms = await use?.rooms() ?? const <({String name, PlanPlace at})>[];
    final bookable = use?.bookable() ?? const <PlaceRef>[];
    return LeaseUse(
      from: monday,
      to: sunday,
      places: [
        for (final p in l.places)
          if (_days(p, l.startsOn, l.effectiveEnd) case final days
              when !days.from.isAfter(sunday) && !(days.last?.isBefore(monday) ?? false))
            _useOf(p, days, l, standing: standing, rooms: rooms, bookable: bookable),
      ],
      after: l.status == LeaseStatus.draft ? const LeaseAfter() : await _afterOf(_lastDays(l)),
    );
  }

  /// One place [p] of [l] in a week with [standing], [rooms] for classes and [bookable] places on the plan; only what lies in
  /// its [days] counts.
  LeasePlaceUse _useOf(
    LeasePlace p,
    ({DateTime from, DateTime? last}) days,
    PremisesLease l, {
    required List<DemoStanding> standing,
    required List<({String name, PlanPlace at})> rooms,
    required List<PlaceRef> bookable,
  }) {
    final on = plan?.call();
    bool inPlace(PlaceRef ref) => _around(ref, on).contains(p.ref);
    final since = use?.startOf(days.from);
    final until = days.last == null ? null : use?.startOf(addCalendarDays(days.last!, 1));
    bool covered(DemoStanding s) => s.endsAt.isAfter(since!) && (until == null || s.startsAt.isBefore(until));
    final here = [for (final s in standing) if (covered(s) && _meeting(s.at.ref, p.ref, on) != null) s];
    final classes = [for (final s in here) if (s.isClass) _told(s)];
    final bookings = [for (final s in here) if (!s.isClass) _told(s)];
    return LeasePlaceUse(
      kind: p.kind,
      id: p.id,
      path: _named(p, p.from ?? l.startsOn).path,
      from: p.from,
      to: p.to,
      bookable: bookable.any(inPlace),
      rooms: [for (final r in rooms) if (inPlace(r.at.ref)) r.name],
      classes: classes.take(_shown).toList(),
      bookings: bookings.take(_shown).toList(),
      classesTotal: classes.length,
      bookingsTotal: bookings.length,
    );
  }

  /// The amounts of the lease [leaseId] that are its rent, by their id.
  Future<Set<String>> rentTerms(String workspaceId, String leaseId) async => {
    for (final l in await fetchLeases(workspaceId))
      if (l.id == leaseId)
        for (final t in l.terms)
          if (t.kind == LeaseTermKind.rent) t.id,
  };

  @override
  Future<List<PremisesLease>> fetchLeases(String workspaceId) async => [
    for (final l in leases)
      // a place is called what the plan calls it now
      if (plan == null || l.places.isEmpty)
        l
      else
        _copy(l, read: (places: [for (final p in l.places) _named(p, p.from ?? l.startsOn)], after: null)),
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
    final gone = l.status == LeaseStatus.draft ? const <PlaceRef, DateTime>{} : _givenBack(l, places);
    return gone.isEmpty ? saved : _answered(saved, gone, draft.requestId);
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
  void _checkCovered(List<LeasePlace> places, {String? id, bool named = true}) {
    _checkOwn(places, named: named);
    for (final l in leases) {
      if (l.id != id && l.status != LeaseStatus.draft && l.status != LeaseStatus.ended) {
        _checkAgainst(l, places, named: named);
      }
    }
  }

  /// Refuses when two running leases cover a place now that a floor or a site changed: with the lease and the place for whoever
  /// [reads] the leases, without them for anybody else.
  void checkFloors({required bool reads}) {
    final running = leases.where((l) => l.status == LeaseStatus.active || l.status == LeaseStatus.noticeGiven).toList()
      ..sort((a, b) => a.startsOn.compareTo(b.startsOn));
    for (final l in running) {
      _checkCovered(l.places, id: l.id, named: reads);
    }
  }

  /// The refusal of a place with its [details]; when it is not [named] it says only that a floor cannot come to that site.
  Never _refusePlace(String message, Map<String, Object?> details, {required bool named}) => throw demoRefused(
    DkCode.dkg11,
    named ? message : 'this floor cannot belong to that site while a lease runs',
    named ? details : {'field': 'site_id', 'reason': 'covered'},
  );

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
  void _checkOwn(List<LeasePlace> places, {required bool named}) {
    for (final (n, a) in places.indexed) {
      final b = places.indexed
          .where((o) => o.$1 != n && _within(a, o.$2) && _bothCovered(a, o.$2.from, o.$2.to) != null)
          .firstOrNull
          ?.$2;
      if (b == null) continue;
      _refusePlace('a place of a lease is named twice', {
        'field': 'places',
        'reason': a.ref == b.ref ? 'twice' : 'part_of',
        'place': _said(a),
        'other': _said(b),
      }, named: named);
    }
  }

  /// Refuses [places] when the running lease [l] covers one of them on the same days; it covers nothing after the day it ends.
  void _checkAgainst(PremisesLease l, List<LeasePlace> places, {required bool named}) {
    final end = l.effectiveEnd;
    for (final b in l.places) {
      final last = b.to == null || (end != null && end.isBefore(b.to!)) ? end : b.to;
      for (final a in places.where((a) => _within(a, b) || _within(b, a))) {
        final both = _bothCovered(a, b.from, last);
        if (both == null) continue;
        _refusePlace('a running lease covers this place already', {
          'field': 'places',
          'reason': 'covered',
          'place': _said(a),
          'other': _said(b),
          'lease': {'id': l.id, 'premises': l.premises, 'supplier_name': l.supplierName},
          'from': isoDay(both.from),
          'to': both.to == null ? null : isoDay(both.to!),
        }, named: named);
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
    return _answered(ended, _lastDays(ended), command.requestId);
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
