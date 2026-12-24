// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "View as" changes who looks, never what was done: a project one person made, its hours and its schedule are there for the
// next one, who goes on with them, while a Demo started over begins with what it was seeded with.
@Timeout(Duration(seconds: 45))
library;

import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/projects/providers/project_schedule_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_visit.dart';

const _ws = demoFreelancerSpaceId;

/// The project the Demo is seeded with, and the one these tests make.
const _seeded = 'kessler-project-website', _made = 'project-leaflet';

/// What the door of the projects, or the one of their schedules, answers under [key]: the ids of the rows.
Future<List<Object?>> _ids(Future<Map<String, Object?>> answer, String key) async => [
  for (final row in (await answer)[key]! as List<Object?>) (row! as Map<String, Object?>)['id'],
];

/// The projects the person of [container] finds.
Future<List<Object?>> _projects(ProviderContainer container) =>
    _ids(container.read(projectCommandProvider)(_ws, 'list', const {}), 'projects');

/// The hours, sales and events the person of [container] finds.
Future<List<Object?>> _entries(ProviderContainer container) =>
    _ids(container.read(projectCommandProvider)(_ws, 'list', const {}), 'entries');

/// The tasks of [project] as the person of [container] finds them.
Future<List<Object?>> _tasks(ProviderContainer container, String project) =>
    _ids(container.read(projectScheduleCommandProvider)(_ws, 'read', {'project': project}), 'tasks');

/// Plans a task [id] of two days in [project] as the person of [container].
Future<void> _plan(ProviderContainer container, String project, String id) =>
    container.read(projectScheduleCommandProvider)(_ws, 'put', {
      'project': project,
      'id': id,
      'title': 'Task $id',
      'phase': '',
      'days': 2,
      'revision': null,
      'links_before': <Map<String, Object?>>[],
      'links': <Map<String, Object?>>[],
    });

/// Makes the project [_made] with an hour of work and a task, and plans a task in the seeded one, as the person of
/// [container].
Future<void> _work(ProviderContainer container) async {
  final projects = container.read(projectCommandProvider);
  await projects(_ws, 'create', const {
    'id': _made,
    'title': 'Leaflet',
    'category': 'Consulting',
    'category_id': null,
    'customer': 'kessler-customer-aires',
    'starts': '2026-05-04',
    'ends': null,
    'hours': 5,
    'budget': '400',
  });
  await projects(_ws, 'add', const {
    'id': 'entry-draft',
    'project': _made,
    'kind': 'Time',
    'label': 'Draft',
    'day': '2026-05-12',
    'minutes': 60,
    'sell': '80',
  });
  await _plan(container, _made, 'task-draft');
  await _plan(container, _seeded, 'task-newsletter');
}

void main() {
  test('a project the owner made, its hours and its schedule are there for the administrator and back', () async {
    final visit = DemoVisit();
    await _work(await visit.lookAs(DemoPersona.owner));

    final admin = await visit.lookAs(DemoPersona.admin);
    // the schedule first: no project was listed for this person before it
    expect(await _tasks(admin, _made), ['task-draft']);
    expect(await _projects(admin), contains(_made));
    expect(await _entries(admin), contains('entry-draft'));
    // and goes on with it
    await _plan(admin, _made, 'task-print');

    final again = await visit.lookAs(DemoPersona.owner);
    expect(await _projects(again), [_seeded, _made]);
    expect(await _entries(again), contains('entry-draft'));
    expect(await _tasks(again, _made), ['task-draft', 'task-print']);
    expect(await _tasks(again, _seeded), hasLength(11));
  });

  test('a Demo started over has the projects and the schedule it was seeded with', () async {
    final visit = DemoVisit();
    await _work(await visit.lookAs(DemoPersona.owner));

    final fresh = await visit.startOver();
    expect(await _projects(fresh), [_seeded]);
    expect(await _entries(fresh), isNot(contains('entry-draft')));
    expect(await _tasks(fresh, _seeded), allOf(hasLength(10), isNot(contains('task-newsletter'))));
  });
}
