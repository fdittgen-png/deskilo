// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The journey of a project's schedule in the reference business, through the app's providers on a Demo scope of its own:
// shared by the scenario checklist.
import 'package:deskilo/features/projects/data/project_schedule_repository.dart';
import 'package:deskilo/features/projects/domain/project_schedule.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/projects/providers/project_schedule_providers.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'demo_outbox_journeys.dart' show withDemoSession;

const _ws = 'ws-1', _project = 'scenario-schedule';

/// The owner plans a room that is painted, carpeted and opened, with the lamps beside the carpet: the plan says when it
/// opens and that the lamps decide nothing. Two more days of carpet open it two working days later, and taken back it opens
/// as before.
Future<bool> projectScheduleJourney() => withDemoSession((fixture, outbox, c) async {
  await c.read(projectCommandProvider)(_ws, 'create', {
    'id': _project,
    'title': 'New meeting room',
    'starts': '2026-05-18',
    'ends': '2026-05-29',
    'budget': null,
  });
  final schedules = ProjectScheduleRepository(c.read(projectScheduleCommandProvider));
  Future<void> add(String id, int days, [String? after]) => schedules.file(
    _ws,
    _project,
    ScheduleChange(
      before: null,
      after: (task: ScheduleTask(id: id, title: id, days: days), links: [if (after != null) TaskLink(after, id)]),
    ),
  );
  await add('paint', 3);
  await add('carpet', 4, 'paint');
  await add('lamps', 1, 'paint');
  await add('open', 0, 'carpet');

  // work is done from Monday to Friday
  Future<Plan> plan() async =>
      (await schedules.read(_ws, _project)).draft((day) => day.weekday <= DateTime.friday).calculate() as Plan;
  final first = await plan();
  final read = await schedules.read(_ws, _project);
  final longer = await schedules.file(_ws, _project, read.changeOf(const TaskPut(PlanTask(id: 'carpet', days: 6)))!);
  final later = await plan();
  await schedules.file(_ws, _project, longer);
  final back = await plan();
  return first.finish == Day.of(2026, 5, 26) &&
      first.criticalPath.join(' ') == 'paint carpet open' &&
      first.tasks['lamps']!.slack == 3 &&
      later.finish == Day.of(2026, 5, 28) &&
      back.finish == first.finish;
});
