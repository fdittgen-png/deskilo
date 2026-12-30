// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page Time (`/time`): a member records their own time on the projects whose team names them, sees whether it was
// accepted, and finds the events that are theirs. A timer measures it where that is easier. It names no price, no customer
// and nobody else's work.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/address_query.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/member_time.dart';
import '../domain/project_work_filter.dart';
import '../providers/member_time_providers.dart';
import '../providers/time_draft_providers.dart';
import 'member_time_alone.dart';
import 'member_time_cards.dart';
import 'member_time_form.dart';
import 'member_timer.dart';
import 'member_timer_changes.dart';
import 'project_period_field.dart';
import 'project_places_part.dart';
import 'project_time_words.dart';
import 'project_words.dart';

/// A member's own time in the current workspace.
class MemberTimeScreen extends ConsumerWidget {
  const MemberTimeScreen({super.key});

  /// Opens the form on [book], for new time or for [again], a time that came back.
  void _open(BuildContext context, WidgetRef ref, String workspaceId, MemberTimeBook book, [MemberTime? again]) {
    final calendar = ref.read(businessCalendarProvider);
    unawaited(
      openMemberTime(
        context,
        workspaceId: workspaceId,
        book: book,
        clock: (today: projectToday(calendar, ref.read(clockProvider).now()), calendar: calendar),
        again: again,
      ),
    );
  }

  /// The main action of the page: Stop while the timer runs, Start while it does not. None where no project takes time; that
  /// is not known while the projects could not be read, and then the timer runs all the same.
  Widget? _timerAction(BuildContext context, WidgetRef ref, String workspaceId, {required bool offered}) {
    final l10n = context.l10n, timer = ref.watch(timeDraftsProvider(workspaceId)).settled;
    if (timer == null) return null;
    final presses = TimerPresses(context, ref, workspaceId);
    if (timer.drafts.running != null) {
      return pageBarAction(
        key: const ValueKey('member-timer-stop'),
        label: l10n.devicesUsbStop,
        onPressed: () => unawaited(presses.stop()),
      );
    }
    if (!offered) return null;
    return pageBarAction(
      key: const ValueKey('member-timer-start'),
      label: l10n.commonStart,
      onPressed: () => unawaited(presses.start()),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final w = ref.watch(currentWorkspaceProvider).settled?.id;
    if (w == null) return Scaffold(appBar: pageBar(context, title: l10n.projectsKindTime));
    final read = ref.watch(memberTimeProvider(w)), book = read.settled;
    // the failure itself is said below; the timer needs no answer of the server
    final unread = book == null && read.error != null;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.projectsKindTime,
        actions: [?_timerAction(context, ref, w, offered: unread || (book?.open.isNotEmpty ?? false))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          MemberTimerPart(workspaceId: w, book: book, offline: unread),
          AsyncReadBody<MemberTimeBook>.part(
            value: read,
            retryKey: const ValueKey('member-time-retry'),
            onRetry: () => ref.invalidate(memberTimeProvider(w)),
            data: (book) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _read(context, ref, w, book),
            ),
          ),
        ],
      ),
    );
  }

  /// What the server has of the person in [book]: their time and their events.
  List<Widget> _read(BuildContext context, WidgetRef ref, String w, MemberTimeBook book) {
    final l10n = context.l10n;
    final period = ProjectWorkPeriod.read((key) => addressQuery(context, key));
    final times = [for (final time in book.newestFirst) if (period.holds(time.day)) time];

    /// Starts the timer for what was done or is to do; null where the project takes no time.
    VoidCallback? again(String project, String label) => book.project(project)?.open ?? false
        ? () => unawaited(TimerPresses(context, ref, w).start(project: project, label: label))
        : null;
    // who invoices the work needs nobody to put them on a project
    final joins = book.open.isEmpty && ref.watch(joinsProjectsProvider);
    return [
      if (book.projects.isEmpty && !joins)
        EmptyState(
          key: const ValueKey('member-time-no-project'),
          icon: Icons.group_add_outlined,
          title: l10n.memberTimeNoProject,
          subtitle: l10n.memberTimeNoProjectHow,
        )
      else if (book.projects.isNotEmpty && book.open.isEmpty)
        Text(l10n.memberTimeAllClosed, key: const ValueKey('member-time-all-closed')),
      if (joins) MemberTimeAlone(workspaceId: w),
      if (book.projects.isNotEmpty || book.times.isNotEmpty) ...[
        _Heading(
          l10n.memberTimeMine,
          // without a project that takes time the page says above what to do
          action: book.open.isEmpty
              ? null
              : TextButton.icon(
                  key: const ValueKey('member-time-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.memberTimeRecord),
                  onPressed: () => _open(context, ref, w, book),
                ),
        ),
        if (book.times.isNotEmpty) ...[
          ProjectPeriodField(
            key: const ValueKey('member-time-period'),
            period: period,
            onChanged: (period) => setAddressQuery(context, period.query),
          ),
          if (times.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(l10n.projectWorkNoneFound, key: const ValueKey('member-time-none-found')),
            )
          else
            // time that waits or came back counts for nothing yet: it is in no total
            Text(
              l10n.projectWorkCounted(projectTimeText(l10n, appFormatOf(context), memberMinutesPosted(times))),
              key: const ValueKey('member-time-total'),
            ),
        ],
        if (book.times.isEmpty)
          EmptyState(
            key: const ValueKey('member-time-none'),
            icon: Icons.timer_outlined,
            title: l10n.projectsTimelineEmpty,
            subtitle: l10n.memberTimeNoneHow,
          ),
        for (final time in times)
          MemberTimeCard(
            workspaceId: w,
            time: time,
            project: book.project(time.project),
            onCorrect: () => _open(context, ref, w, book, time),
            onContinue: again(time.project, time.label),
          ),
      ],
      ProjectPlacesPart(fromTime: true, targets: [for (final p in book.open) memberPlaceTarget(p)]),
      if (book.tasks.isNotEmpty) ...[
        _Heading(l10n.memberTimeTasks),
        for (final task in book.openFirst)
          MemberTaskCard(
            task: task,
            project: book.project(task.project),
            onContinue: again(task.project, [task.label, ?task.place].join(', ')),
          ),
      ],
    ];
  }
}

/// The name of a part of the page, with what can be done there.
class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    // on a narrow page with large text the action goes under the name
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
        ?action,
      ],
    ),
  );
}
