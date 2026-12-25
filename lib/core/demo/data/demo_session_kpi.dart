// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How full the Demo's classes were and who came, by the rules of `kpi_sessions`: which classes count, which places are
// taken, and which teachers have too few customers to be answered alone. Pure Dart over [DemoCountedClass], which the
// rosters and the bookings of the Demo fill.
import 'package:timezone/timezone.dart' as tz;

import '../../text/collation.dart';
import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import 'demo_kpi_domain.dart';

/// How many different customers a teacher needs before the teacher's own figure is answered: the catalogue's number.
final _smallestGroup = kpiDefinitionOf(fillRateKpiId)!.minCohort!;

/// One class of the Demo with what became of its places.
class DemoCountedClass {
  const DemoCountedClass({
    required this.service,
    required this.room,
    required this.startsAt,
    required this.endsAt,
    required this.teachers,
    required this.offered,
    required this.came,
    required this.notCome,
    required this.attendanceOpen,
    required this.cancelledLate,
    required this.waiting,
    required this.people,
    this.id = '',
    Set<String>? holders,
  }) : holders = holders ?? people;

  /// The class's own id; empty where nobody asks for its rows.
  final String id;

  final ({String id, String name}) service;

  /// The name of the room, which is all the Demo knows of it; empty for a class in no room.
  final String room;
  final DateTime startsAt;
  final DateTime endsAt;
  final List<({String id, String name})> teachers;

  /// The places of the class.
  final int offered;
  final int came;
  final int notCome;

  /// The places whose attendance nobody marked.
  final int attendanceOpen;

  /// Everybody who cancelled late, whether or not somebody else took the place.
  final int cancelledLate;

  /// Who still waited when the class began.
  final int waiting;

  /// The customers behind these numbers, by id: teachers are ranked by how many different ones they have.
  final Set<String> people;

  /// Those of [people] who have a place, which is who the amounts of a teacher are counted by; everybody when not told.
  final Set<String> holders;

  /// The places somebody holds at the start.
  int get _standing => came + notCome + attendanceOpen;

  /// The late cancellations whose place stayed empty. A freed place is given on only while the class is full, so what is
  /// still free at the start is what nobody took again.
  int get lateNotRefilled => cancelledLate.clamp(0, (offered - _standing).clamp(0, offered));

  /// The places taken: each counts once, however often it changed hands.
  int get taken => _standing + lateNotRefilled;

  /// Whether the attendance of the class is marked: nobody is open, or somebody already is.
  bool get marked => came + notCome > 0 || attendanceOpen == 0;
}

/// The five figures of [classes].
SessionKpiFigures _figuresOf(Iterable<DemoCountedClass> classes) {
  int sum(int Function(DemoCountedClass c) of) => classes.fold(0, (n, c) => n + of(c));
  final held = classes.length;
  final came = sum((c) => c.came), notCome = sum((c) => c.notCome);
  return SessionKpiFigures(
    sessions: held,
    amounts: {
      fillRateKpiId: (numerator: sum((c) => c.taken), denominator: sum((c) => c.offered)),
      attendanceKpiId: (numerator: came, denominator: came + notCome),
      noShowsKpiId: (numerator: notCome, denominator: classes.where((c) => c.marked).length),
      lateCancellationsKpiId: (numerator: sum((c) => c.lateNotRefilled), denominator: held),
      waitingLengthKpiId: (numerator: sum((c) => c.waiting), denominator: held),
    },
  );
}

/// The teachers of [classes] who stand together: none, or as many of the smallest as have [_smallestGroup] customers
/// between them, or everybody. One small group is never alone there, or it could be told by subtraction.
Set<String> _together(Iterable<DemoCountedClass> classes) {
  final people = <String, Set<String>>{};
  for (final c in classes) {
    for (final t in c.teachers) {
      (people[t.id] ??= {}).addAll(c.people);
    }
  }
  final ranked = people.keys.toList()
    ..sort((a, b) {
      final by = people[a]!.length.compareTo(people[b]!.length);
      return by != 0 ? by : a.compareTo(b);
    });
  final few = ranked.where((t) => people[t]!.length < _smallestGroup).length;
  if (few == 0) return const {};
  for (var n = few; n <= ranked.length; n++) {
    final among = ranked.take(n);
    if ({for (final t in among) ...people[t]!}.length >= _smallestGroup) return among.toSet();
  }
  return ranked.toSet();
}

/// What `kpi_sessions` answers for [classes], a business's own, in `[from, to)` at the moment [now].
SessionsHeldKpi demoSessionsHeld(
  Iterable<DemoCountedClass> classes, {
  required DateTime from,
  required DateTime to,
  required SessionKpiQuery query,
  required DateTime now,
  required String timezone,
}) => DemoHeldQuestion.of(classes, from: from, to: to, query: query, now: now, timezone: timezone).answer();

/// One question on the classes held in a period, answered step by step as the server does: who is asked for, which
/// teachers may be named, then the whole and its parts.
class DemoHeldQuestion {
  /// Asks [query] of those of [classes] that start in `[from, to)` and are over at [now].
  DemoHeldQuestion.of(
    Iterable<DemoCountedClass> classes, {
    required this.from,
    required this.to,
    required this.query,
    required this.now,
    required String timezone,
  }) : zone = workspaceLocationOf(timezone),
       held = [
         for (final c in classes)
           if (!c.startsAt.isBefore(from) && c.startsAt.isBefore(to) && !c.endsAt.isAfter(now)) c,
       ];

  /// The classes that start in the period and are over.
  final List<DemoCountedClass> held;
  final DateTime from;
  final DateTime to;
  final SessionKpiQuery query;
  final DateTime now;

  /// The time zone of the business: its days and hours are read on it.
  final tz.Location zone;

  bool get _byTeacher => query.filterBy == SessionKpiDimension.practitioner;

  /// The classes under a filter other than the teacher's.
  late final asked = [
    for (final c in held)
      if (query.filterBy == null || _byTeacher || keyOf(c, query.filterBy!) == query.filterValue) c,
  ];

  /// The teachers nobody names: one is named only where both the whole period and what is asked allow it.
  late final _hidden = {..._together(held), ..._together(asked)};

  /// The part [c] belongs to under [d], any dimension but the teacher's.
  String keyOf(DemoCountedClass c, SessionKpiDimension d) {
    final local = tz.TZDateTime.from(c.startsAt, zone);
    return switch (d) {
      SessionKpiDimension.service => c.service.id,
      SessionKpiDimension.room => c.room.isEmpty ? SessionKpiQuery.noRoom : c.room,
      SessionKpiDimension.weekday => '${local.weekday}',
      SessionKpiDimension.hour => '${local.hour}',
      SessionKpiDimension.practitioner => throw ArgumentError.value(d, 'd', 'a class can have several teachers'),
    };
  }

  /// The parts [c] belongs to by who gave it.
  Set<String> teacherKeys(DemoCountedClass c) => c.teachers.isEmpty
      ? const {SessionKpiQuery.noRoom}
      : {
          for (final t in c.teachers)
            if (_hidden.contains(t.id)) SessionKpiQuery.others else t.id,
        };

  /// The teachers who may be named in the period, with those who stand together under one key.
  late final Set<String> named = {for (final c in asked) ...teacherKeys(c)};

  /// Whether the teacher asked for has too few customers to be answered.
  bool get withheld {
    if (!_byTeacher) return false;
    const unnamed = {SessionKpiQuery.others, SessionKpiQuery.noRoom};
    if (query.filterValue == SessionKpiQuery.others) {
      return asked.isNotEmpty && asked.every((c) => unnamed.containsAll(teacherKeys(c)));
    }
    return asked.any(
      (c) => c.teachers.any((t) => t.id == query.filterValue) && !teacherKeys(c).contains(query.filterValue),
    );
  }

  /// The classes the figures are made of.
  late final scope = [
    for (final c in asked)
      if (!_byTeacher || teacherKeys(c).contains(query.filterValue)) c,
  ];

  /// The classes of [scope] by the part of the cut they belong to; nothing without a cut.
  Map<String, List<DemoCountedClass>> _placed() {
    final cut = query.cut;
    final out = <String, List<DemoCountedClass>>{};
    if (cut == null) return out;
    for (final c in scope) {
      for (final key in cut == SessionKpiDimension.practitioner ? teacherKeys(c) : {keyOf(c, cut)}) {
        (out[key] ??= []).add(c);
      }
    }
    return out;
  }

  /// The names of the parts that have one, by key.
  Map<String, String> _names() => {
    for (final c in scope)
      ...switch (query.cut) {
        SessionKpiDimension.service => {c.service.id: c.service.name},
        SessionKpiDimension.room when c.room.isNotEmpty => {c.room: c.room},
        SessionKpiDimension.practitioner => {for (final t in c.teachers) t.id: t.name},
        _ => const <String, String>{},
      },
  };

  /// The whole answer.
  SessionsHeldKpi answer() {
    if (withheld) return _answer(quality: const {KpiQuality.unavailable}, reasons: const ['group_too_small']);
    final placed = _placed();
    final others = placed.remove(SessionKpiQuery.others);
    final names = _names();
    final parts = [
      for (final MapEntry(:key, :value) in placed.entries)
        SessionKpiPart(key: key, name: names[key] ?? '', figures: _figuresOf(value)),
    ]..sort((a, b) => _order(a, b, query.cut));
    // everybody among the others would be one small group under another name
    final named = parts.any((p) => p.key != SessionKpiQuery.noRoom);
    final open = scope.any((c) => c.attendanceOpen > 0), running = to.isAfter(now);
    return _answer(
      whole: _figuresOf(scope),
      parts: parts,
      others: others == null || !named ? null : _figuresOf(others),
      overlap: query.cut == SessionKpiDimension.practitioner && scope.any((c) => teacherKeys(c).length > 1),
      quality: {if (scope.isEmpty) KpiQuality.notApplicable, if (open || running) KpiQuality.partial},
      reasons: [
        if (scope.isEmpty) 'nothing_offered',
        if (open) 'attendance_open',
        if (running) 'period_not_over',
        if (others != null) 'group_too_small',
      ],
    );
  }

  /// The answer with what every answer carries.
  SessionsHeldKpi _answer({
    SessionKpiFigures? whole,
    List<SessionKpiPart> parts = const [],
    SessionKpiFigures? others,
    bool overlap = false,
    required Set<KpiQuality> quality,
    required List<String> reasons,
  }) => SessionsHeldKpi(
    from: from,
    to: to,
    cut: query.cut,
    whole: whole,
    parts: parts,
    others: others,
    partsOverlap: overlap,
    quality: quality,
    reasons: reasons,
    computedAt: now,
  );
}

/// Days and hours in their own order, the rest by name, and what has no name last.
int _order(SessionKpiPart a, SessionKpiPart b, SessionKpiDimension? cut) {
  if (cut == SessionKpiDimension.weekday || cut == SessionKpiDimension.hour) {
    return int.parse(a.key).compareTo(int.parse(b.key));
  }
  if (a.name.isEmpty != b.name.isEmpty) return a.name.isEmpty ? 1 : -1;
  final byName = compareNames(a.name, b.name);
  return byName != 0 ? byName : a.key.compareTo(b.key);
}

/// [answer] in the words `kpi_sessions` sends; null for anything that is not an answer on classes. A group too small has
/// no figures here either.
Map<String, Object?>? demoSessionsHeldJson(Object? answer) => switch (answer) {
  final SessionsHeldKpi k => {
    'from': k.from.toUtc().toIso8601String(),
    'to': k.to.toUtc().toIso8601String(),
    'cut': k.cut?.name,
    ...?_groupJson(k.whole),
    'parts': [for (final p in k.parts) {'key': p.key, 'name': p.name, ...?_groupJson(p.figures)}],
    'others': _groupJson(k.others),
    'parts_overlap': k.partsOverlap,
    'quality': [
      for (final q in k.quality) q.name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}'),
    ],
    'reasons': k.reasons,
    'computed_at': k.computedAt.toUtc().toIso8601String(),
  },
  _ => null,
};

/// One group of classes with its five figures, as the server sends it.
Map<String, Object?>? _groupJson(SessionKpiFigures? f) => f == null
    ? null
    : {
        'sessions': f.sessions,
        'figures': {
          for (final MapEntry(:key, :value) in f.amounts.entries)
            key: {'numerator': value.numerator, 'denominator': value.denominator},
        },
      };
