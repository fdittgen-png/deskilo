// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the setup guide's button for the first time leads, read from the projects for the workspace, which never imports
// them.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../core/data/read_to_end.dart';
import '../core/navigation/routes.dart';
import '../core/time/business_calendar.dart';
import '../core/time/clock.dart';
import '../features/projects/presentation/project_words.dart' show projectToday;
import '../features/projects/providers/project_providers.dart';
import '../features/workspace/application/setup_goal_choosing.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The work of the only project that is open and has begun; null when there is none or more than one.
final setupTimePageFromProjects = setupTimePageProvider.overrideWith((ref) async {
  // read without waiting: after a wait the projects would be watched too late; this runs again once the business is known
  final workspace = ref.watch(currentWorkspaceProvider).value;
  if (workspace == null) return null;
  // the day is the one the business has when its projects are there
  final (book, today) = await readToEnd(ref, () async => (
    await ref.watch(projectListProvider(workspace.id).future),
    isoDay(projectToday(ref.read(businessCalendarProvider), ref.read(clockProvider).now())),
  ));
  final running = [
    for (final project in book.openProjects)
      if (project.starts.compareTo(today) <= 0) project,
  ];
  return running.length == 1 ? Routes.moneyProject(running.single.id, tab: ProjectTab.work) : null;
});
