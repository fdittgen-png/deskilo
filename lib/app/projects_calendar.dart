// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S2) -- the projects' dated work on the calendar, composed where the app is assembled: the calendar does not
// import the projects, so the app reads the project book and hands the hub its dated entries as calendar items. Only
// the work that carries a date and an hour shows (a recorded time, a task with its hour), each in the projects'
// own section of its day, opening its project; undated work and the project itself stay off the calendar. Who may
// see the projects sees it: Sales with standalone invoicing, to who issues invoices (the Projects menu entry's rule).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/calendar/calendar_item.dart';
import '../core/calendar/calendar_projects.dart';
import '../features/projects/domain/project.dart';
import '../features/projects/providers/project_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The projects' dated work, as the calendar hub takes it.
const CalendarProjects projectsOnCalendar = CalendarProjects(offered: _offered, items: _items, retry: _retry);

bool _offered(WidgetRef ref) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  return features.contains(WorkspaceFeature.invoicing) &&
      features.contains(WorkspaceFeature.standaloneInvoicing) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);
}

AsyncValue<List<CalendarItem>> _items(WidgetRef ref, DateTime from, DateTime to) {
  final workspace = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspace == null) return const AsyncData([]);
  return ref.watch(projectBookProvider(workspace)).whenData((book) => projectCalendarItems(book, from, to));
}

void _retry(WidgetRef ref) => ref.invalidate(projectBookProvider);

/// The entries of [book] dated in `[from, to)`, as calendar items of the projects' kind: the entry's label (else
/// its project's title), its project beside it, its time span, and its project's record to open.
List<CalendarItem> projectCalendarItems(ProjectBook book, DateTime from, DateTime to) => [
  for (final entry in book.timedBetween(from, to))
    if (entry.atTime case final at?)
      CalendarItem(
        kind: CalendarKind.project,
        id: 'project-entry-${entry.id}',
        at: at,
        until: entry.minutes > 0 ? at.add(Duration(minutes: entry.minutes)) : null,
        memberId: '',
        title: entry.label.isEmpty ? book.project(entry.project)?.title ?? '' : entry.label,
        body: entry.label.isEmpty ? '' : book.project(entry.project)?.title ?? '',
        link: ProjectLink(entry.project),
      ),
];
