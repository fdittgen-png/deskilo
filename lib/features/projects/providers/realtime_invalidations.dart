// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the projects feature caches, by table. Composed in
// lib/app/realtime_invalidations.dart. None of these tables is on the change
// feed: the entries serve this app's own writes (savedTo).
import '../../../core/realtime/invalidation_registry.dart';
import 'project_providers.dart';
import 'project_schedule_providers.dart';

/// The reads of the projects feature that show each table.
final projectsInvalidations = [
  InvalidationContribution(const ['freelance_projects', 'project_entries'], [projectBookProvider]),
  InvalidationContribution(const ['project_tasks', 'project_task_links'], [projectScheduleProvider]),
];
