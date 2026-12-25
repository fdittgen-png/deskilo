// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The five figures of the classes held, in the Demo, by the rules of `kpi_sessions`: the reference week worked out by
// hand, a cut, the teachers who stand together, and a week in which nothing was offered.
import 'package:deskilo/core/demo/data/demo_session_kpi.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:flutter_test/flutter_test.dart';

final _from = DateTime.utc(2026, 6, 28, 23), _to = DateTime.utc(2026, 7, 5, 23), _now = DateTime.utc(2026, 7, 10);

/// [n] customers whose ids begin with [prefix].
Set<String> _people(String prefix, int n) => {for (var i = 0; i < n; i++) '$prefix$i'};

/// One class of the week in London: [day] and [hour] are what the clock on the wall says.
DemoCountedClass _held(
  int day,
  int hour, {
  required int offered,
  int came = 0,
  int missed = 0,
  int open = 0,
  int late = 0,
  int waiting = 0,
  String service = 'yoga',
  String room = 'Blue room',
  List<String> teachers = const ['ana'],
  Set<String>? people,
}) {
  final start = DateTime.utc(2026, 7, day, hour - 1);
  return DemoCountedClass(
    service: (id: service, name: service),
    room: room,
    startsAt: start,
    endsAt: start.add(const Duration(hours: 1)),
    teachers: [for (final t in teachers) (id: t, name: t.toUpperCase())],
    offered: offered,
    came: came,
    notCome: missed,
    attendanceOpen: open,
    cancelledLate: late,
    waiting: waiting,
    people: people ?? _people('$day-$hour-', came + missed + open + late + waiting),
  );
}

/// Five classes: 12 + 10 + 10 + 10 + 10 = 52 places. 9 + 8 + 8 + 6 + 5 = 36 came, 1 + 1 = 2 did not, one cancelled late
/// and left the place empty: 36 + 2 + 1 = 39 taken, 39 / 52 = 75.0 %.
final _week = [
  _held(1, 9, offered: 12, came: 9, missed: 1),
  _held(1, 18, offered: 10, came: 8, missed: 1, service: 'pilates'),
  _held(2, 9, offered: 10, came: 8, late: 1, room: ''),
  _held(3, 9, offered: 10, came: 6, service: 'pilates'),
  _held(4, 10, offered: 10, came: 5),
];

/// What the Demo answers for [classes] in the week.
SessionsHeldKpi _ask(List<DemoCountedClass> classes, {SessionKpiQuery query = const SessionKpiQuery(), DateTime? now}) =>
    demoSessionsHeld(classes, from: _from, to: _to, query: query, now: now ?? _now, timezone: 'Europe/London');

/// Above and below the line of [id].
(int, int) _of(SessionKpiFigures? f, String id) => (f!.amounts[id]!.numerator, f.amounts[id]!.denominator);

void main() {
  test('the reference week: 52 offered, 39 taken, 36 came, 2 did not, 1 late and not refilled, 75.0 %', () {
    final k = _ask(_week);
    expect(k.whole!.sessions, 5);
    expect(_of(k.whole, fillRateKpiId), (39, 52));
    expect(k.whole!.ratioOf(fillRateKpiId), 0.75);
    expect(_of(k.whole, attendanceKpiId), (36, 38));
    expect(k.whole!.countOf(noShowsKpiId), 2);
    expect(k.whole!.countOf(lateCancellationsKpiId), 1);
    expect(k.whole!.countOf(waitingLengthKpiId), 0);
    expect(k.quality, isEmpty);
    expect(k.reasons, isEmpty);
  });

  test('a place taken again counts once: two of two standing leave nothing of the late cancellation', () {
    final k = _ask([_held(1, 9, offered: 2, came: 2, late: 1, waiting: 1)]);
    expect(_of(k.whole, fillRateKpiId), (2, 2));
    expect(k.whole!.countOf(lateCancellationsKpiId), 0);
    expect(k.whole!.countOf(waitingLengthKpiId), 1);
  });

  test('only classes that are over and start in the period', () {
    final k = _ask([
      ..._week,
      _held(6, 9, offered: 10, came: 5), // Monday after
      _held(5, 20, offered: 10, open: 3), // not over at the moment asked
    ], now: DateTime.utc(2026, 7, 5, 19, 30));
    expect(k.whole!.sessions, 5);
    expect(k.reasons, ['period_not_over']);
    expect(k.quality, {KpiQuality.partial});
  });

  test('attendance that is not marked everywhere is said, and is no missed class', () {
    final k = _ask([_held(1, 9, offered: 10, came: 2), _held(2, 9, offered: 10, open: 4)]);
    expect(_of(k.whole, attendanceKpiId), (2, 2));
    expect(_of(k.whole, noShowsKpiId), (0, 1), reason: 'one of the two classes is marked');
    expect(_of(k.whole, fillRateKpiId), (6, 20));
    expect(k.reasons, ['attendance_open']);
  });

  test('nothing offered is none, never 0', () {
    final k = _ask(const []);
    expect(k.whole!.sessions, 0);
    expect(k.whole!.ratioOf(fillRateKpiId), isNull);
    expect(k.whole!.countOf(noShowsKpiId), isNull);
    expect(k.quality, {KpiQuality.notApplicable});
    expect(k.reasons, ['nothing_offered']);
  });

  test('the cuts add up to the whole; days and hours keep their order on the clock of the business', () {
    SessionsHeldKpi cut(SessionKpiDimension d) => _ask(_week, query: SessionKpiQuery(cut: d));
    final days = cut(SessionKpiDimension.weekday);
    expect([for (final p in days.parts) p.key], ['3', '4', '5', '6']);
    expect(_of(days.parts.first.figures, fillRateKpiId), (19, 22));
    expect([for (final p in cut(SessionKpiDimension.hour).parts) p.key], ['9', '10', '18']);
    final rooms = cut(SessionKpiDimension.room);
    expect([for (final p in rooms.parts) (p.key, p.name)], [('Blue room', 'Blue room'), (SessionKpiQuery.noRoom, '')]);
    expect(rooms.parts.fold<int>(0, (n, p) => n + _of(p.figures, fillRateKpiId).$1), 39);
    expect([for (final p in cut(SessionKpiDimension.service).parts) p.name], ['pilates', 'yoga']);
  });

  group('teachers', () {
    const byTeacher = SessionKpiQuery(cut: SessionKpiDimension.practitioner);
    DemoCountedClass by(List<String> teachers, Set<String> people) =>
        _held(1, 9, offered: 10, came: people.length, teachers: teachers, people: people);

    test('those with fewer than five customers stand together, unnamed', () {
      final k = _ask([
        by(['ana'], _people('a', 9)),
        by(['ben'], _people('b', 3)),
        by(['cho'], _people('c', 4)),
      ], query: byTeacher);
      expect([for (final p in k.parts) (p.key, p.name)], [('ana', 'ANA')]);
      expect(_of(k.others, fillRateKpiId), (7, 20));
      expect(k.reasons, ['group_too_small']);
    });

    test('one small group alone is hidden behind the next one, not told by subtraction', () {
      final k = _ask([
        by(['ana'], _people('a', 9)),
        by(['ben'], _people('b', 3)),
        by(['dia'], _people('d', 6)),
      ], query: byTeacher);
      expect([for (final p in k.parts) p.key], ['ana']);
      expect(_of(k.others, fillRateKpiId), (9, 20));
    });

    test('everybody small: nobody is shown, not even together', () {
      final k = _ask([by(['ben'], _people('b', 3))], query: byTeacher);
      expect(k.parts, isEmpty);
      expect(k.others, isNull);
      expect(k.reasons, ['group_too_small']);
      expect(_of(k.whole, fillRateKpiId), (3, 10));
    });

    test('a class given by two stands under both', () {
      final k = _ask([by(['ana', 'dia'], _people('a', 6))], query: byTeacher);
      expect([for (final p in k.parts) p.key], ['ana', 'dia']);
      expect(k.partsOverlap, isTrue);
      expect(_of(k.whole, fillRateKpiId), (6, 10));
    });

    test('asked for one who is too small, nothing is answered', () {
      final k = _ask([by(['ana'], _people('a', 9)), by(['ben'], _people('b', 3)), by(['cho'], _people('c', 4))],
          query: const SessionKpiQuery(filterBy: SessionKpiDimension.practitioner, filterValue: 'ben'));
      expect(k.whole, isNull);
      expect(k.quality, {KpiQuality.unavailable});
    });
  });
}
