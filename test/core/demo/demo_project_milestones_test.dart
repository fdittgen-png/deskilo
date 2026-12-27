// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's milestones answer as the server does: the percentage, the one line of a price, and the same refusals.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/features/projects/data/project_milestone_repository.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/domain/project_milestone.dart';
import 'package:flutter_test/flutter_test.dart';

const _w = 'ws-1', _p = 'studio-project-open-house';
const _workshop = 'open-house-milestone-workshop', _day = 'open-house-milestone-day';

void main() {
  late Future<Map<String, Object?>> Function(String, String, Map<String, Object?>) door;
  late ProjectRepository projects;
  late ProjectMilestoneRepository milestones;
  setUp(() {
    door = demoProjects(() => throw StateError('no sales'), () => throw StateError('no purchases'));
    projects = ProjectRepository(door);
    milestones = ProjectMilestoneRepository(door, demoProjectMilestoneDoor(door));
  });

  Future<ProjectMilestone> read(String id) async => (await milestones.of(_w, _p)).firstWhere((m) => m.id == id);
  Future<void> act(ProjectMilestoneAct act, String id, {String? day}) async =>
      milestones.change(_w, act, await read(id), day: day);
  Future<int?> percent() async => (await projects.overview(_w, _p)).percent;
  Future<ProjectEntry?> line(String milestone) async => (await projects.work(_w, _p)).entries
      .where((e) => e.kind == ProjectKind.sale && e.milestone == milestone)
      .firstOrNull;
  ProjectMilestoneDraft draft(String id, {String? amount, int weight = 20, int? revision}) => ProjectMilestoneDraft(
    id: id,
    project: _p,
    title: 'Drawings',
    weight: weight,
    due: null,
    amount: amount,
    needsAcceptance: false,
    revision: revision,
  );
  Matcher refuses(String field, String reason) => throwsA(
    isA<Object>().having(serverErrorCode, 'code', DkCode.dkg11).having(
      (e) => jsonDecode(serverErrorDetails(e)!),
      'detail',
      allOf(containsPair('field', field), containsPair('reason', reason)),
    ),
  );

  test('weights 20, 30 and 50: 20 %, and 50 % after the first workshop, with one line of its price', () async {
    final before = await projects.overview(_w, _p);
    expect((before.percent, before.nextMilestone?.id), (20, _workshop));
    final workshop = await read(_workshop);
    await milestones.change(_w, ProjectMilestoneAct.achieve, workshop);
    await milestones.change(_w, ProjectMilestoneAct.achieve, workshop);
    expect(await percent(), 50);
    final entries = (await projects.work(_w, _p)).entries.where((e) => e.milestone == _workshop);
    expect(entries.map((e) => '${e.sell} ${e.state}'), ['2160 ${ProjectEntryState.ready}']);
    expect((await read(_workshop)).line?.state, ProjectEntryState.ready);
  });

  test('a milestone the customer accepts has its line only then', () async {
    final day = await read(_day);
    await milestones.save(
      _w,
      ProjectMilestoneDraft(id: _day, project: _p, title: day.title, weight: 50, due: day.due, amount: '99.50',
        needsAcceptance: true, revision: day.revision),
    );
    await act(ProjectMilestoneAct.achieve, _day);
    expect((await read(_day)).state, ProjectMilestoneState.awaiting);
    expect(await line(_day), isNull);
    await expectLater(projects.close(_w, _p), refuses('project', 'open_work'));
    await act(ProjectMilestoneAct.accept, _day);
    expect('${(await line(_day))?.sell}', '99.5');
    await act(ProjectMilestoneAct.reopen, _day);
    expect(await line(_day), isNull);
    expect((await read(_day)).state, ProjectMilestoneState.planned);
  });

  test('a price holds the open hours under it, and an extra stays billable', () async {
    await milestones.save(_w, draft('m-1'));
    final hour = (await projects.work(_w, _p)).entries.firstWhere((e) => e.kind == ProjectKind.time);
    await milestones.put(_w, hour, 'm-1');
    expect(await milestones.save(_w, draft('m-1', amount: '100', revision: 1)), 1);
    Future<ProjectEntryState?> state() async =>
        (await projects.work(_w, _p)).entries.firstWhere((e) => e.id == hour.id).state;
    expect(await state(), ProjectEntryState.notBillable);
    await milestones.put(_w, hour, 'm-1', extra: true);
    expect(await state(), ProjectEntryState.ready);
  });

  test('two people change one milestone: the second is told, and nothing is merged', () async {
    await milestones.save(_w, draft('m-1'));
    await milestones.save(_w, draft('m-1', weight: 30, revision: 1));
    await expectLater(
      milestones.save(_w, draft('m-1', weight: 40, revision: 1)),
      throwsA(isA<Object>().having(serverErrorCode, 'code', DkCode.dk409)),
    );
    expect((await read('m-1')).weight, 30);
  });

  test('what the server refuses is refused, and the same request has one effect', () async {
    await milestones.save(_w, draft('m-1'));
    await milestones.save(_w, draft('m-1'));
    expect((await read('m-1')).revision, 1);
    await expectLater(milestones.save(_w, draft('m-2', weight: 1001)), refuses('weight', 'too_large'));
    await expectLater(milestones.save(_w, draft('m-2', amount: '1.234')), refuses('amount', 'precision'));
    await expectLater(act(ProjectMilestoneAct.achieve, 'm-1', day: '2999-01-01'), refuses('day', 'in_future'));
    await expectLater(act(ProjectMilestoneAct.accept, 'm-1'), refuses('id', 'no_acceptance_needed'));
    await act(ProjectMilestoneAct.achieve, _workshop);
    await expectLater(projects.remove(_w, id: (await line(_workshop))!.id, project: _p), refuses('id', 'milestone_line'));
    await act(ProjectMilestoneAct.archive, _workshop);
    expect((await line(_workshop))?.state, ProjectEntryState.ready, reason: 'its open line stays offered');
    await expectLater(act(ProjectMilestoneAct.remove, _workshop), refuses('id', 'in_use'));
    await act(ProjectMilestoneAct.remove, 'm-1');
    expect((await milestones.of(_w, _p)).map((m) => m.id), isNot(contains('m-1')));
  });

  test('the days asked for name their milestones, and an app of the last release hears of none', () async {
    final due = DateTime.parse('${(await read(_workshop)).due}T12:00:00Z');
    final book = await projects.dated(_w, due, due.add(const Duration(hours: 1)));
    expect(book.milestones.map((m) => (m.id, m.project)), [(_workshop, _p)]);
    final list = await door(_w, 'list', {'states': true});
    expect('$list', isNot(contains('milestone')));
  });
}
