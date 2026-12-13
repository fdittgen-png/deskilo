// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S3) -- the planner's Projects choice beside the rooms and the practitioners: the projects' dated work of the
// day or the week, one column a day, each piece of work the row a class is on the calendar, opening its project's
// record. The app reads it (projects_calendar.dart), so the planner imports nothing of the projects.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/calendar/calendar_item.dart';
import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/loading_view.dart';
import '../../features/calendar/presentation/widgets/calendar_item_row.dart';
import '../desk_calendar/desk_calendar.dart' show DeskView, deskSpanOf;
import '../projects_calendar.dart';
import 'desk_planner.dart';

/// The address word of the Projects choice (`cols=projects`).
const String plannerProjectsColumns = 'projects';

/// Whether the day or the week shows the projects' dated work: chosen, and offered to this person.
bool plannerProjectsShown(WidgetRef ref, DeskPlannerAddress address) =>
    address.projects &&
    (address.view == PlannerView.day || address.view == PlannerView.week) &&
    projectsOnCalendar.offered(ref);

/// The days the day or the week shows: the one day, or the week's seven.
List<DateTime> plannerShownDays(DeskPlannerAddress address, int firstWeekday) {
  if (address.view == PlannerView.day) return [address.day];
  final span = deskSpanOf(DeskView.week, address.day, firstWeekday);
  return [for (var d = span.from; d.isBefore(span.to); d = DateTime(d.year, d.month, d.day + 1)) d];
}

/// The projects' dated work on [days] (date-only, in order), a column each.
class PlannerProjectsBoard extends ConsumerWidget {
  const PlannerProjectsBoard({required this.days, required this.calendar, super.key});

  final List<DateTime> days;
  final WorkspaceCalendar calendar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = days.last;
    final read = projectsOnCalendar.items(
      ref,
      calendar.at(days.first.year, days.first.month, days.first.day),
      calendar.at(last.year, last.month, last.day + 1),
    );
    if (read.hasError && !read.hasValue) {
      return ReadFailureBanner(error: read.error!, onRetry: () => projectsOnCalendar.retry(ref));
    }
    final items = read.value;
    if (items == null) return const LoadingView();
    final format = ref.watch(appFormatProvider);
    return Row(
      key: const ValueKey('planner-projects'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days)
          Expanded(
            child: ListView(
              key: ValueKey('planner-projects-${isoDay(day)}'),
              padding: AppSpacing.smAll,
              children: [
                Text(format.dates(DateShape.weekdayMonthDay).format(day), style: Theme.of(context).textTheme.titleSmall),
                for (final item in items)
                  if (calendar.dateOf(item.at) == day)
                    CalendarItemRow(
                      item: item,
                      memberName: '',
                      coloured: true,
                      onTap: () {
                        if (item.link case ProjectLink(:final id)) unawaited(context.push<void>('${Routes.moneyProjects}/$id'));
                      },
                    ),
              ],
            ),
          ),
      ],
    );
  }
}
