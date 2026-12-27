// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The journey of a project's milestones in the reference business, through the app's providers on a Demo scope of its own:
// shared by the scenario checklist.
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/data/project_milestone_repository.dart';
import 'package:deskilo/features/projects/domain/project_milestone.dart';
import 'package:deskilo/features/projects/providers/project_milestone_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';

import 'demo_outbox_journeys.dart' show withDemoSession;

const _ws = 'ws-1', _project = 'studio-project-open-house';

/// The open house is 20 % delivered. The owner achieves the first workshop today: it is half delivered, the workshop's
/// price is ready to invoice, and the day itself comes next. The same step on what was read before is answered again, a
/// change made on it is refused.
Future<bool> projectMilestonesJourney() => withDemoSession((fixture, outbox, c) async {
  final milestones = c.read(projectMilestoneRepositoryProvider);
  Future<ProjectMilestone> workshop() async =>
      (await milestones.of(_ws, _project)).singleWhere((m) => m.title == 'First workshop');
  Future<(int?, String?)> stands() async {
    final read = await c.refresh(projectOverviewProvider((workspaceId: _ws, project: _project)).future);
    return (read.percent, read.nextMilestone?.title);
  }

  final before = await stands(), old = await workshop();
  await milestones.change(_ws, ProjectMilestoneAct.achieve, old);
  await milestones.change(_ws, ProjectMilestoneAct.achieve, old);
  final after = await stands(), done = await workshop();
  final refused = await milestones
      .change(_ws, ProjectMilestoneAct.archive, old)
      .then((_) => false, onError: projectMilestoneChanged);
  return before == (20, 'First workshop') &&
      after == (50, 'The day itself') &&
      done.ready &&
      refused &&
      (await workshop()).revision == done.revision;
});
