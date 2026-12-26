// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S2) -- the projects' dated work on the calendar, composed where the app is assembled: the calendar does not
// import the projects, so the app reads the dated entries of the days shown and hands them to the hub as calendar items. Only
// the work that carries a date and an hour shows (a recorded time, a task with its hour), each in the projects'
// own section of its day, opening its project; undated work and the project itself stay off the calendar. On another
// member's calendar, the work that member does, whoever filed it; a server of before does not say who does it, and there
// it is the work they recorded (the entry carries the account that filed it). Who may
// see the projects sees it: Sales with standalone invoicing, to who issues invoices (the Projects menu entry's rule).
import 'package:flutter/foundation.dart' show visibleForTesting;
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

/// All the dated work, or with [memberId] (another member's calendar) the work that member does. A book that does not say
/// who does what is asked for the work they recorded: the entry carries the account that filed it, and the member names
/// theirs, so only then is the list of members read.
AsyncValue<List<CalendarItem>> _items(WidgetRef ref, DateTime from, DateTime to, {String? memberId}) {
  final workspace = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
  if (workspace == null) return const AsyncData([]);
  final book = projectsWithWork(
    ref.watch(projectListProvider(workspace)),
    ref.watch(projectDatedWorkProvider((workspaceId: workspace, from: from, to: to))),
  );
  if (memberId == null) return book.whenData((book) => projectCalendarItems(book, from, to));
  if (book.value?.knowsTeam ?? true) {
    return book.whenData((book) => projectCalendarItems(book, from, to, worker: memberId));
  }
  final members = ref.watch(workspaceMembersProvider);
  // #4414 kept: the members' failure is handed on as the work's, which the hub shows with its banner
  if (members.hasError && !members.hasValue) return AsyncError(members.error!, members.stackTrace ?? StackTrace.empty);
  final account = members.value?.where((m) => m.id == memberId).firstOrNull?.userId;
  if (members.value == null) return const AsyncLoading();
  // a member the list does not hold recorded nothing the person may see
  if (account == null) return book.whenData((_) => const []);
  return book.whenData((book) => projectCalendarItems(book, from, to, recordedBy: account));
}

/// Asks again for the days shown and the members, and for the projects when it was they that could not be read.
void _retry(WidgetRef ref) {
  final workspace = ref.read(currentWorkspaceProvider).value?.id;
  // #4414 kept: the hub draws the failure; here it only decides what is asked again
  if (workspace != null && ref.read(projectListProvider(workspace)).hasError) ref.invalidate(projectListProvider);
  ref
    ..invalidate(projectDatedWorkProvider)
    ..invalidate(workspaceMembersProvider);
}

/// The entries of [book] dated in `[from, to)` (with [worker], those that member does; with [recordedBy], those that
/// account recorded), as calendar items of the projects' kind: the entry's label (else its project's title), its project
/// beside it, its time span, and its project's record to open.
@visibleForTesting
List<CalendarItem> projectCalendarItems(
  ProjectBook book,
  DateTime from,
  DateTime to, {
  String? recordedBy,
  String? worker,
}) => [
  for (final entry in book.timedBetween(from, to, recordedBy: recordedBy, worker: worker))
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
