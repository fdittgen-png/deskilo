// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page Time (`/time`): a member records their own time on the projects whose team names them, sees whether it was
// accepted, and finds the events that are theirs. It names no price, no customer and nobody else's work.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/member_time.dart';
import '../providers/member_time_providers.dart';
import 'member_time_cards.dart';
import 'member_time_form.dart';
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
        today: projectToday(calendar, ref.read(clockProvider).now()),
        calendar: calendar,
        again: again,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final w = ref.watch(currentWorkspaceProvider).settled?.id;
    if (w == null) return Scaffold(appBar: pageBar(context, title: l10n.projectsKindTime));
    final read = ref.watch(memberTimeProvider(w)), book = read.settled;
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.projectsKindTime,
        actions: [
          pageBarAction(
            key: const ValueKey('member-time-add'),
            label: l10n.memberTimeRecord,
            // without a project that takes time the page says below what to do
            onPressed: book == null || book.open.isEmpty ? null : () => _open(context, ref, w, book),
          ),
        ],
      ),
      body: AsyncReadBody<MemberTimeBook>(
        value: read,
        retryKey: const ValueKey('member-time-retry'),
        onRetry: () => ref.invalidate(memberTimeProvider(w)),
        data: (book) => ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            if (book.projects.isEmpty)
              EmptyState(
                key: const ValueKey('member-time-no-project'),
                icon: Icons.group_add_outlined,
                title: l10n.memberTimeNoProject,
                subtitle: l10n.memberTimeNoProjectHow,
              )
            else if (book.open.isEmpty)
              Text(l10n.memberTimeAllClosed, key: const ValueKey('member-time-all-closed')),
            if (book.projects.isNotEmpty || book.times.isNotEmpty) ...[
              _Heading(l10n.memberTimeMine),
              if (book.times.isEmpty)
                EmptyState(
                  key: const ValueKey('member-time-none'),
                  icon: Icons.timer_outlined,
                  title: l10n.projectsTimelineEmpty,
                  subtitle: l10n.memberTimeNoneHow,
                ),
              for (final time in book.newestFirst)
                MemberTimeCard(
                  workspaceId: w,
                  time: time,
                  project: book.project(time.project),
                  onCorrect: () => _open(context, ref, w, book, time),
                ),
            ],
            if (book.tasks.isNotEmpty) ...[
              _Heading(l10n.memberTimeTasks),
              for (final task in book.openFirst) MemberTaskCard(task: task, project: book.project(task.project)),
            ],
          ],
        ),
      ),
    );
  }
}

/// The name of a part of the page.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
  );
}
