// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts the Demo answers its project book in, by the rules of the server: the projects, the entries of one project, or
// the entries with an hour between two moments, at most a thousand in one answer.
import 'package:timezone/timezone.dart' as tz;

import 'demo_project_team.dart' show demoProjectRefused;

typedef _Row = Map<String, Object?>;

/// The questions [demoProjectPart] answers.
const demoProjectParts = {'projects', 'entries', 'dated'};

/// The most entries one answer holds.
const _partLength = 1000;

/// The longest time the dated work is asked for at once.
const _longest = Duration(days: 400);

/// The hour [e] is at; null for an entry without one.
DateTime? _hourOf(_Row e) => DateTime.tryParse('${e['at_time']}');

/// The moment the day of [e] begins in the time zone [zone]; without one, in UTC.
DateTime _dayOf(_Row e, String? zone) {
  final day = DateTime.parse('${e['day']}');
  return zone == null
      ? DateTime.utc(day.year, day.month, day.day)
      : tz.TZDateTime(tz.getLocation(zone), day.year, day.month, day.day).toUtc();
}

/// Compares two hours: an entry without one comes after those that have one.
int _byHour(DateTime? a, DateTime? b) => switch ((a, b)) {
  (null, null) => 0,
  (null, _) => 1,
  (_, null) => -1,
  (final a?, final b?) => a.compareTo(b),
};

/// Answers [op] with [data] out of the whole book [listed]; what suppliers asked last is told to a person who [buys]. The
/// days are those of the time zone [zone] of the business.
Map<String, Object?> demoProjectPart(
  Map<String, Object?> listed,
  String op,
  Map<String, Object?> data, {
  required bool buys,
  String? zone,
}) {
  final projects = [...listed['projects']! as List<Object?>].cast<_Row>();
  if (op == 'projects') return {'projects': projects};
  final all = [...listed['entries']! as List<Object?>].cast<_Row>();
  final dated = op == 'dated';
  if (!dated && !projects.any((p) => p['id'] == data['project'])) throw demoProjectRefused('project', 'unknown');
  // an event without an hour stands at the begin of its day among those that have one
  DateTime? hourOf(_Row e) => _hourOf(e) ?? (dated ? _dayOf(e, zone) : null);
  final within = dated ? _between(data, zone) : (_Row e) => e['project'] == data['project'];
  int order(_Row a, _Row b) => [
    if (!dated) '${b['day']}'.compareTo('${a['day']}'),
    _byHour(hourOf(a), hourOf(b)),
    '${a['id']}'.compareTo('${b['id']}'),
  ].firstWhere((c) => c != 0, orElse: () => 0);
  final after = data['after'];
  if (after != null && (after is! _Row || after['id'] == null || after[dated ? 'at_time' : 'day'] == null)) {
    throw demoProjectRefused('after', 'invalid');
  }
  final asked = all.where(within).toList()..sort(order);
  final rest = after is _Row ? asked.where((e) => order(after, e) < 0).toList() : asked;
  final part = rest.take(_partLength).toList();
  return {
    'entries': part,
    'next': rest.length > part.length
        ? {'id': part.last['id'], 'at_time': part.last['at_time'] ?? hourOf(part.last)?.toIso8601String(), if (!dated) 'day': part.last['day']}
        : null,
    'total': asked.length,
    if (buys && !dated && after == null) 'last_costs': _lastCosts(all..sort(order)),
  };
}

/// Which entries have an hour between the two moments of [data], and with `whole_days` which events without one stand on a
/// day of [zone] these touch; missing or turned round, or too far apart, the moments are refused.
bool Function(_Row) _between(_Row data, String? zone) {
  final from = DateTime.tryParse('${data['from']}'), to = DateTime.tryParse('${data['to']}');
  if (from == null) throw demoProjectRefused('from', 'missing');
  if (to == null) throw demoProjectRefused('to', 'missing');
  if (!to.isAfter(from)) throw demoProjectRefused('to', 'before_start');
  if (to.difference(from) > _longest) throw demoProjectRefused('to', 'too_long');
  return (e) => switch (_hourOf(e)) {
    final at? => !at.isBefore(from) && at.isBefore(to),
    null when data['whole_days'] == true && e['kind'] == 'Event' => () {
      final begins = _dayOf(e, zone), next = DateTime.parse('${e['day']}').add(const Duration(days: 1));
      return begins.isBefore(to) && _dayOf({'day': next.toIso8601String().substring(0, 10)}, zone).isAfter(from);
    }(),
    null => false,
  };
}

/// What each supplier asked last for an hour among [entries], the last day first. Time that does not count yet says nothing.
_Row _lastCosts(List<_Row> entries) {
  final costs = <String, Object?>{};
  for (final e in entries) {
    final waits = e['state'] == 'awaiting' || e['state'] == 'returned';
    if (e['kind'] != 'Time' || waits || e['cost_net'] == null) continue;
    if (e['supplier'] case final String supplier) costs.putIfAbsent(supplier, () => e['cost_net']);
  }
  return costs;
}
