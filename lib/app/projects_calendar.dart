// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S2) -- the projects' dated work on the calendar, composed where the app is assembled: the calendar does not
// import the projects, so the app reads the dated entries of the days shown and hands them to the hub as calendar items. The
// work that carries a date and an hour shows (a recorded time, a task with its hour) and, as a whole day, a planned event
// without an hour; each opens its project. Recorded work without an hour and the project itself stay off. On another
// member's calendar, the work that member does, whoever filed it; a server of before does not say who does it, and there
// it is the work they recorded (the entry carries the account that filed it). Who may
// see the projects sees it: Sales with standalone invoicing, to who issues invoices (the Projects menu entry's rule). A
// member who records their own time sees that and the events they do, on their own calendar only, and is led to their page
// Time; a person who may do both sees the business's work, once.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/calendar/calendar_item.dart';
import '../core/calendar/calendar_projects.dart';
import '../core/time/business_calendar.dart';
import '../core/time/workspace_calendar.dart';
import '../features/projects/domain/member_time.dart';
import '../features/projects/domain/project.dart';
import '../features/projects/presentation/project_words.dart' show projectAt;
import '../features/projects/providers/member_time_providers.dart';
import '../features/projects/providers/project_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The projects' dated work, as the calendar hub takes it.
const CalendarProjects projectsOnCalendar = CalendarProjects(offered: _offered, items: _items, retry: _retry);

bool _offered(WidgetRef ref) => seesProjectBook(ref) || seesOwnProjectTime(ref);

/// Whether the person records their own time: the rule of the page Time.
bool seesOwnProjectTime(WidgetRef ref) =>
    ref.watch(enabledFeaturesSyncProvider).containsAll({
      WorkspaceFeature.standaloneInvoicing,
      WorkspaceFeature.projectTime,
    }) &&
    ref.watch(myPermissionsProvider).contains(WorkspacePermission.recordProjectTime);

/// Whether the person sees the work of the whole business: the rule of the Projects menu entry.
bool seesProjectBook(WidgetRef ref) {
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
  final days = CalendarDays(from, to, ref.watch(businessCalendarProvider));
  if (!seesProjectBook(ref) && seesOwnProjectTime(ref)) {
    // what somebody else does is not told to a member who records their own time
    if (memberId != null && memberId != ref.watch(myMemberProvider).value?.id) return const AsyncData([]);
    return ref.watch(memberTimeProvider(workspace)).whenData((book) => memberCalendarItems(book, days));
  }
  final book = projectsWithWork(
    ref.watch(projectListProvider(workspace)),
    ref.watch(projectDatedWorkProvider((workspaceId: workspace, from: from, to: to))),
  );
  if (memberId == null) {
    return book.whenData((book) => [...projectCalendarItems(book, days), ...milestoneCalendarItems(book, days)]);
  }
  if (book.value?.knowsTeam ?? true) {
    return book.whenData((book) => projectCalendarItems(book, days, worker: memberId));
  }
  final members = ref.watch(workspaceMembersProvider);
  // #4414 kept: the members' failure is handed on as the work's, which the hub shows with its banner
  if (members.hasError && !members.hasValue) return AsyncError(members.error!, members.stackTrace ?? StackTrace.empty);
  final account = members.value?.where((m) => m.id == memberId).firstOrNull?.userId;
  if (members.value == null) return const AsyncLoading();
  // a member the list does not hold recorded nothing the person may see
  if (account == null) return book.whenData((_) => const []);
  return book.whenData((book) => projectCalendarItems(book, days, recordedBy: account));
}

/// Asks again for the days shown and the members, and for the projects when it was they that could not be read.
void _retry(WidgetRef ref) {
  final workspace = ref.read(currentWorkspaceProvider).value?.id;
  // #4414 kept: the hub draws the failure; here it only decides what is asked again
  if (workspace != null && ref.read(projectListProvider(workspace)).hasError) ref.invalidate(projectListProvider);
  ref
    ..invalidate(projectDatedWorkProvider)
    ..invalidate(memberTimeProvider)
    ..invalidate(workspaceMembersProvider);
}

/// The half-open range `[from, to)` the calendar shows, and its days as [calendar], the business's, has them.
@visibleForTesting
class CalendarDays {
  const CalendarDays(this.from, this.to, this.calendar);

  final DateTime from, to;

  /// The business's calendar; null while it is not known, when the days are those of UTC.
  final WorkspaceCalendar? calendar;

  /// The moment [day] begins in the business, or the day [later] days after it.
  DateTime beginOf(DateTime day, [int later = 0]) =>
      projectAt(calendar, DateTime(day.year, day.month, day.day + later), 0, 0).toUtc();

  /// Whether the range touches [day]; one that ends at midnight does not touch the day that begins there.
  bool touches(DateTime day) => beginOf(day).isBefore(to) && beginOf(day, 1).isAfter(from);

  /// Whether [at] lies in the range.
  bool holds(DateTime at) => !at.isBefore(from) && at.isBefore(to);
}

/// The entries of [book] on [days] (with [worker], those that member does; with [recordedBy], those that account
/// recorded), as calendar items of the projects' kind that open their project's record.
@visibleForTesting
List<CalendarItem> projectCalendarItems(ProjectBook book, CalendarDays days, {String? recordedBy, String? worker}) => [
  for (final entry in [
    ...book.wholeDays(days.touches, recordedBy: recordedBy, worker: worker),
    ...book.timedBetween(days.from, days.to, recordedBy: recordedBy, worker: worker),
  ])
    _itemOf(
      days,
      id: entry.id,
      label: entry.label,
      // where it takes place stands beside the project it belongs to
      project: [?book.project(entry.project)?.title, ?entry.place].join(' · '),
      when: (day: entry.day, at: entry.atTime, minutes: entry.minutes),
      link: ProjectLink(entry.project),
    ),
];

/// The milestones of [book] due on [days], each for the whole of its day. They lead to the milestones of their project.
@visibleForTesting
List<CalendarItem> milestoneCalendarItems(ProjectBook book, CalendarDays days) => [
  for (final m in book.milestones)
    if (m.due case final due? when days.touches(DateTime.parse(due)))
      if (m.project case final project?)
        _itemOf(
          days,
          id: 'milestone-${m.id}',
          label: m.title,
          project: book.project(project)?.title ?? '',
          when: (day: due, at: null, minutes: 0),
          link: ProjectLink(project, milestones: true),
        ),
];

/// What a member does themselves on [days]: the events given to them and the time they recorded with its hour, also while
/// it waits for a decision; time that was declined counts for nothing and is left out. Each leads to their page Time.
@visibleForTesting
List<CalendarItem> memberCalendarItems(MemberTimeBook book, CalendarDays days) => [
  for (final (:id, :label, :project, :place, :span) in [
    for (final t in book.tasks)
      if (t.atTime == null ? days.touches(DateTime.parse(t.day)) : days.holds(t.atTime!))
        (id: t.id, label: t.label, project: t.project, place: t.place, span: t.span),
    for (final t in book.times)
      if (t.atTime case final at? when t.state != MemberTimeState.returned && days.holds(at))
        (id: t.id, label: t.label, project: t.project, place: null, span: t.span),
  ])
    _itemOf(
      days,
      id: id,
      label: label,
      project: [?book.project(project)?.title, ?place].join(' · '),
      when: span,
      link: MemberTimeLink(project),
    ),
];

/// One piece of work as a calendar item: its [label], else the title of its [project]; the project beside it; its span, or
/// the whole of its day where it has no hour.
CalendarItem _itemOf(
  CalendarDays days, {
  required String id,
  required String label,
  required String project,
  required MemberTimeSpan when,
  required CalendarLink link,
}) => CalendarItem(
  kind: CalendarKind.project,
  id: 'project-entry-$id',
  at: when.at ?? days.beginOf(DateTime.parse(when.day)),
  until: when.at != null && when.minutes > 0 ? when.at!.add(Duration(minutes: when.minutes)) : null,
  allDay: when.at == null,
  memberId: '',
  title: label.isEmpty ? project : label,
  body: label.isEmpty ? '' : project,
  link: link,
);
