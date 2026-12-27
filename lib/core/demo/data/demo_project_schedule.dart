// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers the schedules' door (`project_schedule_v1`) from memory, over the projects its other door holds. The app
// layer installs it (lib/app/projects_door_wiring.dart), so this file names no projects type.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../demo_clock.dart';
import '../demo_fixture.dart';
import '../demo_table.dart';
import 'demo_projects.dart' show demoProjectMarks;

/// One JSON object of the door.
typedef _Row = Map<String, Object?>;

/// Tasks, told apart by their id.
DemoTable<_Row> _tasks([Iterable<_Row> rows = const []]) => DemoTable((task) => task['id'] as String?, rows);

/// The tasks of one project and what waits for what.
typedef _Plan = ({DemoTable<_Row> tasks, List<_Row> links});

/// The plans of a visit, by project, kept beside its fixture as the projects themselves are.
final _plansOf = Expando<Map<Object?, _Plan>>('demo project schedules');

/// The plans a visit begins with.
Map<Object?, _Plan> _seeded() => {'kessler-project-website': _website()};

/// The schedules of the projects that [projects] lists, in memory for the [visit], whichever person looks; without one, for
/// this door alone. As on the server a task that changed since it was read is refused, a link somebody else made since
/// stays, one they took out stays out, and tasks never wait for each other in a circle.
Future<Map<String, Object?>> Function(String w, String op, Map<String, Object?> data) demoProjectSchedule(
  Future<Map<String, Object?>> Function(String w, String op, Map<String, Object?> data) projects, {
  DemoFixture? visit,
}) {
  final plans = visit == null ? _seeded() : _plansOf[visit] ??= _seeded();
  return (w, op, data) async {
    final listed = (await projects(w, 'projects', const {}))['projects']! as List<_Row>;
    final project = listed.where((p) => p['id'] == data['project']).firstOrNull;
    if (project == null) {
      throw Refusal(
        code: DkCode.dkg11,
        message: 'unknown project',
        details: jsonEncode({'field': 'project', 'reason': 'unknown'}),
      );
    }
    final (:tasks, :links) = plans[project['id']] ??= (tasks: _tasks(), links: []);
    if (op == 'read') {
      return {
        for (final key in ['title', 'starts', 'ends']) key: project[key],
        'tasks': [...tasks],
        'links': [...links],
        'milestones': ?await demoProjectMarks(projects, w, project['id']),
      };
    }
    final id = data['id'] as String?, seen = data['revision'] as int?;
    final at = tasks.indexOfId(id);
    // sent twice, a new task is one task and one taken out is out
    if (op == 'remove' && at < 0) return {};
    if (at < 0 ? seen != null : tasks[at]['revision'] != (seen ?? 1)) {
      throw Refusal(code: DkCode.dk409, message: 'the task changed', details: jsonEncode({'reason': 'task_changed'}));
    }
    if (op == 'put' && seen == null && at >= 0) return {'revision': 1};
    if (op == 'remove') {
      links.removeWhere((link) => link['from'] == id || link['to'] == id);
      tasks.removeAt(at);
      return {};
    }
    final task = {...data, 'revision': (seen ?? 0) + 1};
    final before = _takeLinks(task, 'links_before'), after = _takeLinks(task, 'links');
    // what is sent as it was read is left as it stands here, also when somebody else took it out meanwhile
    final fresh = [...after.where((link) => !before.any((read) => _same(read, link)))];
    final filed = [
      ...links.where((link) => !_holds(fresh, link) && (_holds(after, link) || !_holds(before, link))),
      ...fresh,
    ];
    if (_inACircle(id, filed)) {
      throw Refusal(
        code: DkCode.dkg11,
        message: 'the tasks would wait for each other',
        details: jsonEncode({'field': 'links', 'reason': 'circle'}),
      );
    }
    links
      ..clear()
      ..addAll(filed);
    tasks.upsert(task);
    return {'revision': task['revision']};
  };
}

/// Takes the links under [key] out of what was sent for a task; none when it names none.
List<_Row> _takeLinks(_Row task, String key) => [...?(task.remove(key) as List<_Row>?)];

/// Whether [links] has one between the two tasks of [link].
bool _holds(List<_Row> links, _Row link) =>
    links.any((other) => other['from'] == link['from'] && other['to'] == link['to']);

/// Whether [a] and [b] are one link, of the same kind and with the same days between.
bool _same(_Row a, _Row b) => ['from', 'to', 'kind', 'lag'].every((key) => a[key] == b[key]);

/// Whether what waits for the task [id] over [links] leads back to it.
bool _inACircle(String? id, List<_Row> links) {
  final reached = <Object?>{}, open = <Object?>[id];
  while (open.isNotEmpty) {
    final from = open.removeLast();
    for (final link in links.where((link) => link['from'] == from)) {
      if (link['to'] == id) return true;
      if (reached.add(link['to'])) open.add(link['to']);
    }
  }
  return false;
}

/// The plan of the Domaine des Aires' website. The goals and the pages' order are settled, the design is under way and is
/// shown tomorrow, a day later than promised; what follows waits for it, with the photos of the vineyard and the booking of
/// tastings beside the pages.
_Plan _website() {
  final today = demoDateOf(demoSeedNow);
  String? day(int? offset) => offset == null ? null : isoDay(DateTime(today.year, today.month, today.day + offset));
  _Row task(String id, String phase, String title, int days, {int? notBefore, int? promised, (int, int)? done}) => {
    'id': 'website-$id',
    'title': title,
    'phase': phase,
    'days': days,
    'not_before': day(notBefore),
    'promised': day(promised),
    'done_from': day(done?.$1),
    'done_to': day(done?.$2),
    'revision': 1,
  };
  _Row link(String from, String to) => {'from': 'website-$from', 'to': 'website-$to', 'kind': 'finish_start', 'lag': 0};
  return (
    tasks: _tasks([
      task('goals', 'Concept', 'Agree the goals', 2, done: (-14, -13)),
      task('order', 'Concept', 'Order of the pages', 3, done: (-9, -7)),
      task('design', 'Design', 'Design', 5),
      task('approved', 'Design', 'Design approved', 0, notBefore: 1, promised: 0),
      task('photos', 'Making', 'Photos of the vineyard', 2, notBefore: 5),
      task('pages', 'Making', 'Pages and texts', 6),
      task('tastings', 'Making', 'Booking of tastings', 4),
      task('review', 'Opening', 'Review with the customer', 1),
      task('changes', 'Opening', 'Changes after the review', 2),
      task('live', 'Opening', 'Website live', 0, promised: 16),
    ]),
    links: [
      link('goals', 'order'),
      link('order', 'design'),
      link('design', 'approved'),
      link('goals', 'photos'),
      link('approved', 'pages'),
      link('approved', 'tastings'),
      link('photos', 'review'),
      link('pages', 'review'),
      link('tastings', 'review'),
      link('review', 'changes'),
      link('changes', 'live'),
    ],
  );
}
