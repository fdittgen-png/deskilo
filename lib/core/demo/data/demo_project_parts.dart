// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts the Demo answers its project book in, by the rules of the server: the projects, the entries of one project, or
// the entries with an hour between two moments, at most a thousand in one answer.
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

/// Compares two hours: an entry without one comes after those that have one.
int _byHour(DateTime? a, DateTime? b) => switch ((a, b)) {
  (null, null) => 0,
  (null, _) => 1,
  (_, null) => -1,
  (final a?, final b?) => a.compareTo(b),
};

/// Answers [op] with [data] out of the whole book [listed]; what suppliers asked last is told to a person who [buys].
Map<String, Object?> demoProjectPart(
  Map<String, Object?> listed,
  String op,
  Map<String, Object?> data, {
  required bool buys,
}) {
  final projects = [...listed['projects']! as List<Object?>].cast<_Row>();
  if (op == 'projects') return {'projects': projects};
  final all = [...listed['entries']! as List<Object?>].cast<_Row>();
  final dated = op == 'dated';
  if (!dated && !projects.any((p) => p['id'] == data['project'])) throw demoProjectRefused('project', 'unknown');
  final within = dated ? _between(data) : (_Row e) => e['project'] == data['project'];
  int order(_Row a, _Row b) => [
    if (!dated) '${b['day']}'.compareTo('${a['day']}'),
    _byHour(_hourOf(a), _hourOf(b)),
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
        ? {'id': part.last['id'], 'at_time': part.last['at_time'], if (!dated) 'day': part.last['day']}
        : null,
    'total': asked.length,
    if (buys && !dated && after == null) 'last_costs': _lastCosts(all..sort(order)),
  };
}

/// Which entries have an hour between the two moments of [data]; missing or turned round, or too far apart, they are refused.
bool Function(_Row) _between(_Row data) {
  final from = DateTime.tryParse('${data['from']}'), to = DateTime.tryParse('${data['to']}');
  if (from == null) throw demoProjectRefused('from', 'missing');
  if (to == null) throw demoProjectRefused('to', 'missing');
  if (!to.isAfter(from)) throw demoProjectRefused('to', 'before_start');
  if (to.difference(from) > _longest) throw demoProjectRefused('to', 'too_long');
  return (e) => switch (_hourOf(e)) {
    final at? => !at.isBefore(from) && at.isBefore(to),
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
